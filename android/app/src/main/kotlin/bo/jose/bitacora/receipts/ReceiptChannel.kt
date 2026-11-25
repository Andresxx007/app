package bo.jose.bitacora.receipts

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Puente para cifrar y descifrar recibos con la clave del Keystore. Solo recibe
 * y devuelve bytes: no lee ni escribe archivos, no usa red.
 */
object ReceiptChannel {
    const val NAME = "bo.jose.bitacora/receipts"

    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            val bytes = call.argument<ByteArray>("bytes")
            if (bytes == null) {
                result.error("bad_args", "Faltan los datos", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "encrypt" -> run(result) { ReceiptCrypto.encrypt(ReceiptCrypto.keystoreKey(), bytes) }
                "decrypt" -> run(result) { ReceiptCrypto.decrypt(ReceiptCrypto.keystoreKey(), bytes) }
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
                main.post { result.error("receipt_corrupt", e.message, null) }
            } catch (e: Exception) {
                main.post { result.error("receipt_error", e.message, null) }
            }
        }
    }
}
