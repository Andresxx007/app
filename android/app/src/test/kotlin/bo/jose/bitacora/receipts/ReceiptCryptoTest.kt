package bo.jose.bitacora.receipts

import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** Se prueba con una clave de software: el Keystore real solo existe en el teléfono. */
class ReceiptCryptoTest {
    private fun newKey(): SecretKey =
        KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()

    private val photo = ByteArray(200_000) { (it * 31 + 7).toByte() }

    @Test
    fun descifrarDevuelveLoMismo() {
        val key = newKey()
        val blob = ReceiptCrypto.encrypt(key, photo)
        assertArrayEquals(photo, ReceiptCrypto.decrypt(key, blob))
    }

    @Test
    fun elCifradoNoDejaVerElContenido() {
        val blob = ReceiptCrypto.encrypt(newKey(), photo)
        // El cuerpo cifrado no debe parecerse al original en ningún tramo.
        val body = blob.copyOfRange(13, blob.size)
        assertFalse(body.copyOfRange(0, photo.size).contentEquals(photo))
        var same = 0
        for (i in photo.indices) if (body[i] == photo[i]) same++
        assertTrue("Demasiados bytes iguales: $same", same < photo.size / 50)
        assertTrue(blob.size > photo.size)
    }

    @Test
    fun cadaCifradoUsaUnVectorDistinto() {
        val key = newKey()
        val a = ReceiptCrypto.encrypt(key, photo)
        val b = ReceiptCrypto.encrypt(key, photo)
        assertFalse(a.contentEquals(b))
    }

    private fun assertFails(block: () -> Unit) {
        try {
            block()
            fail("Debía fallar")
        } catch (e: ReceiptCryptoException) {
            assertTrue(!e.message.isNullOrBlank())
        }
    }

    @Test
    fun unArchivoManipuladoFallaConUnErrorClaro() {
        val key = newKey()
        val blob = ReceiptCrypto.encrypt(key, photo)
        blob[blob.size / 2] = (blob[blob.size / 2] + 1).toByte()
        assertFails { ReceiptCrypto.decrypt(key, blob) }
    }

    @Test
    fun cambiarLaVersionTambienFalla() {
        val key = newKey()
        val blob = ReceiptCrypto.encrypt(key, photo)
        blob[0] = 2
        assertFails { ReceiptCrypto.decrypt(key, blob) }
    }

    @Test
    fun otraClaveNoAbreElArchivo() {
        val blob = ReceiptCrypto.encrypt(newKey(), photo)
        assertFails { ReceiptCrypto.decrypt(newKey(), blob) }
    }

    @Test
    fun unArchivoIncompletoFalla() {
        val key = newKey()
        assertFails { ReceiptCrypto.decrypt(key, ByteArray(5)) }
        val blob = ReceiptCrypto.encrypt(key, photo)
        assertFails { ReceiptCrypto.decrypt(key, blob.copyOf(blob.size - 1)) }
    }
}
