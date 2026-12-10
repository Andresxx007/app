package bo.jose.bitacora.groups

import android.os.Handler
import android.os.Looper
import bo.jose.bitacora.receipts.ReceiptCrypto
import bo.jose.bitacora.receipts.ReceiptCryptoException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import javax.crypto.spec.SecretKeySpec

/**
 * Cifra y descifra paquetes de grupo (.btg) con AES-256-GCM.
 * La clave la manda Dart (derivada del código de invitación): así el otro
 * teléfono puede abrir el archivo. Mismo formato que los recibos.
 */
object GroupPackageChannel {
    const val NAME = "bo.jose.bitacora/group_package"

    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            val bytes = call.argument<ByteArray>("bytes")
            val key = call.argument<ByteArray>("key")
            if (bytes == null || key == null || key.size != 32) {
                result.error("bad_args", "Faltan datos o la clave no es de 32 bytes", null)
                return@setMethodCallHandler
            }
            val secret = SecretKeySpec(key, "AES")
            when (call.method) {
                "encrypt" -> run(result) { ReceiptCrypto.encrypt(secret, bytes) }
                "decrypt" -> run(result) { ReceiptCrypto.decrypt(secret, bytes) }
                else -> result.notImplemented()
            }
        }
    }

    private fun run(result: MethodChannel.Result, work: () -> ByteArray) {
        worker.execute {
            try {
                val out = work()
                main.post { result.success(out) }
            } catch (e: ReceiptCryptoException) {
                main.post { result.error("group_corrupt", e.message, null) }
            } catch (e: Exception) {
                main.post { result.error("group_error", e.message, null) }
            }
        }
    }
}
