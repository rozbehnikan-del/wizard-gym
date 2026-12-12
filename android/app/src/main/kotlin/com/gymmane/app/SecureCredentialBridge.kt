package com.gymmane.app

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import android.util.Base64

object SecureCredentialBridge {
    private const val ANDROID_KEYSTORE = "AndroidKeyStore"
    private const val NAME = "gymmane_secure_credentials"
    private const KEY_ALIAS = "gymmane_native_auth_v1"
    private const CHANNEL = "gymmane/secure"

    fun write(context: Context, key: String, value: String): Boolean = try {
        val ciphertext = encrypt(context, value.toByteArray(Charsets.UTF_8))
        context.getSharedPreferences(NAME, Context.MODE_PRIVATE)
            .edit().putString(key, ciphertext).commit()
    } catch (_: Exception) {
        false
    }

    fun read(context: Context, key: String): String? = try {
        val ciphertext = context.getSharedPreferences(NAME, Context.MODE_PRIVATE).getString(key, null)
            ?: return null
        String(decrypt(context, ciphertext), Charsets.UTF_8)
    } catch (_: Exception) {
        null
    }

    fun delete(context: Context, key: String): Boolean =
        context.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit().remove(key).commit()

    private fun secretKey(): SecretKey {
        val store = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val existing = store.getKey(KEY_ALIAS, null) as? SecretKey
        if (existing != null) return existing

        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return generator.generateKey()
    }

    private fun encrypt(context: Context, value: ByteArray): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encrypted = cipher.doFinal(value)
        val payload = cipher.iv + encrypted
        return Base64.encodeToString(payload, Base64.NO_WRAP)
    }

    private fun decrypt(context: Context, value: String): ByteArray {
        val payload = Base64.decode(value, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        val ivSize = 12
        val iv = payload.copyOfRange(0, ivSize)
        val encrypted = payload.copyOfRange(ivSize, payload.size)
        cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(128, iv))
        return cipher.doFinal(encrypted)
    }

    const val CHANNEL_NAME = CHANNEL
}
