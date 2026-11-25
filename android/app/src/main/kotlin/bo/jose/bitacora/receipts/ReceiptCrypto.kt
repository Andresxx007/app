package bo.jose.bitacora.receipts

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** El archivo no se pudo descifrar: está dañado, manipulado o es de otra clave. */
class ReceiptCryptoException(message: String, cause: Throwable? = null) :
    Exception(message, cause)

/**
 * Cifrado de recibos: AES-256-GCM. La clave vive en el Keystore de Android y
 * nunca sale de él. No usa red ni guarda nada en disco por sí misma.
 *
 * Formato: `[versión=1][IV de 12 bytes][texto cifrado + etiqueta GCM]`. La
 * versión va autenticada, así que cambiarla también hace fallar el descifrado.
 */
object ReceiptCrypto {
    const val KEY_ALIAS = "bitacora_receipts_v1"
    private const val TRANSFORM = "AES/GCM/NoPadding"
    private const val VERSION: Byte = 1
    private const val IV_LEN = 12
    private const val TAG_BITS = 128
    private val random = SecureRandom()

    fun encrypt(key: SecretKey, plain: ByteArray): ByteArray {
        val iv = ByteArray(IV_LEN).also { random.nextBytes(it) }
        val cipher = Cipher.getInstance(TRANSFORM)
        cipher.init(Cipher.ENCRYPT_MODE, key, GCMParameterSpec(TAG_BITS, iv))
        cipher.updateAAD(byteArrayOf(VERSION))
        val ct = cipher.doFinal(plain)
        return byteArrayOf(VERSION) + iv + ct
    }

    /** @throws ReceiptCryptoException si el contenido no es auténtico. */
    fun decrypt(key: SecretKey, blob: ByteArray): ByteArray {
        if (blob.size < 1 + IV_LEN + TAG_BITS / 8) {
            throw ReceiptCryptoException("El archivo está incompleto")
        }
        if (blob[0] != VERSION) {
            throw ReceiptCryptoException("Formato de recibo desconocido")
        }
        return try {
            val iv = blob.copyOfRange(1, 1 + IV_LEN)
            val cipher = Cipher.getInstance(TRANSFORM)
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, iv))
            cipher.updateAAD(byteArrayOf(VERSION))
            cipher.doFinal(blob, 1 + IV_LEN, blob.size - 1 - IV_LEN)
        } catch (e: GeneralSecurityException) {
            throw ReceiptCryptoException("El archivo está dañado o fue modificado", e)
        }
    }

    /** La clave del Keystore; se crea la primera vez. */
    fun keystoreKey(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore",
        )
        gen.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setRandomizedEncryptionRequired(true)
                .build(),
        )
        return gen.generateKey()
    }
}
