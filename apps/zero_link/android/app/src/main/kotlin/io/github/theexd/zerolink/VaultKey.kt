package io.github.theexd.zerolink

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.spec.GCMParameterSpec

private const val STORE = "AndroidKeyStore"
private const val NAME = "ssh_vault"
private const val NONCE = 12

/**
 * The key of the SSH vault, made on first use. The file holds it encrypted by a key that never
 * leaves the Android Keystore. A file that cannot be read any more is an error and stays.
 */
fun vaultKey(context: Context): ByteArray {
    val file = AtomicFile(File(context.noBackupFilesDir, "${NAME}_key"))
    val store = KeyStore.getInstance(STORE).apply { load(null) }
    val cipher = Cipher.getInstance("AES/GCM/NoPadding")
    if (file.baseFile.exists()) {
        val saved = file.readFully()
        cipher.init(Cipher.DECRYPT_MODE, store.getKey(NAME, null), GCMParameterSpec(128, saved, 0, NONCE))
        return cipher.doFinal(saved, NONCE, saved.size - NONCE)
    }
    val purposes = KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
    val spec = KeyGenParameterSpec.Builder(NAME, purposes)
        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
        .setKeySize(256)
        .build()
    val outer = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE).run {
        init(spec)
        generateKey()
    }
    val key = ByteArray(32).also { SecureRandom().nextBytes(it) }
    cipher.init(Cipher.ENCRYPT_MODE, outer)
    val out = file.startWrite()
    try {
        out.write(cipher.iv + cipher.doFinal(key))
        file.finishWrite(out)
    } catch (e: Exception) {
        file.failWrite(out)
        throw e
    }
    return key
}
