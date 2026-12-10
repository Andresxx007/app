package bo.jose.bitacora.groups

import bo.jose.bitacora.receipts.ReceiptCrypto
import bo.jose.bitacora.receipts.ReceiptCryptoException
import javax.crypto.spec.SecretKeySpec
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.fail
import org.junit.Test

/** AES del paquete de grupo con clave aportada (código de invitación). */
class GroupPackageCryptoTest {
    private fun keyFrom(seed: Byte): SecretKeySpec {
        val bytes = ByteArray(32) { (it + seed).toByte() }
        return SecretKeySpec(bytes, "AES")
    }

    private val payload = "BITACORA_GROUP_V1\n{\"hello\":true}".toByteArray()

    @Test
    fun idaYVueltaConClaveDelCodigo() {
        val key = keyFrom(7)
        val blob = ReceiptCrypto.encrypt(key, payload)
        assertArrayEquals(payload, ReceiptCrypto.decrypt(key, blob))
    }

    @Test
    fun otraClaveNoAbre() {
        val blob = ReceiptCrypto.encrypt(keyFrom(1), payload)
        try {
            ReceiptCrypto.decrypt(keyFrom(2), blob)
            fail("Debía fallar")
        } catch (e: ReceiptCryptoException) {
            assertFalse(e.message.isNullOrBlank())
        }
    }

    @Test
    fun elCifradoNoDejaElJsonLegible() {
        val blob = ReceiptCrypto.encrypt(keyFrom(3), payload)
        val asText = String(blob, Charsets.ISO_8859_1)
        assertFalse(asText.contains("BITACORA_GROUP_V1"))
        assertFalse(asText.contains("hello"))
    }
}
