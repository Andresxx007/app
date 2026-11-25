package bo.jose.bitacora.capture

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Cola cifrada de notificaciones por procesar. Cada notificación es un archivo
 * propio en `noBackupFilesDir/capture_queue/`, cifrado con AES-GCM. La clave
 * vive solo en el Keystore de Android y no se puede sacar del teléfono.
 *
 * Solo guarda paquete, título, texto y hora. Se vacía al procesar, borra lo que
 * tenga más de 7 días y nunca pasa de [MAX] registros. Si algo falla al cifrar,
 * el registro se descarta: jamás se escribe texto sin cifrar.
 */
object CaptureQueue {
    private const val ALIAS = "bitacora_capture_key"
    private const val KEYSTORE = "AndroidKeyStore"
    private const val DIR = "capture_queue"
    private const val EXT = ".q"
    private const val MAX = 300
    const val TTL_MS = 7L * 24 * 60 * 60 * 1000

    class Item(
        val id: String,
        val pkg: String,
        val title: String,
        val text: String,
        val time: Long,
    )

    private fun dir(ctx: Context): File {
        val d = File(ctx.applicationContext.noBackupFilesDir, DIR)
        if (!d.exists()) d.mkdirs()
        return d
    }

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance(KEYSTORE)
        ks.load(null)
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        gen.init(
            KeyGenParameterSpec.Builder(
                ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return gen.generateKey()
    }

    private fun seal(plain: ByteArray): ByteArray {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key())
        val iv = c.iv
        val ct = c.doFinal(plain)
        val out = ByteArray(1 + iv.size + ct.size)
        out[0] = iv.size.toByte()
        System.arraycopy(iv, 0, out, 1, iv.size)
        System.arraycopy(ct, 0, out, 1 + iv.size, ct.size)
        return out
    }

    private fun open(blob: ByteArray): ByteArray {
        val ivLen = blob[0].toInt()
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(
            Cipher.DECRYPT_MODE,
            key(),
            GCMParameterSpec(128, blob, 1, ivLen),
        )
        return c.doFinal(blob, 1 + ivLen, blob.size - 1 - ivLen)
    }

    private fun files(ctx: Context): List<File> =
        (dir(ctx).listFiles { f -> f.isFile && f.name.endsWith(EXT) } ?: emptyArray())
            .sortedBy { it.name }

    /** Hora (ms) con la que se nombró el archivo; 0 si el nombre no sirve. */
    private fun stamp(f: File): Long =
        f.name.substringBefore('_').toLongOrNull() ?: 0L

    /** Guarda una notificación cifrada. Devuelve false si no se pudo. */
    @Synchronized
    fun add(ctx: Context, pkg: String, title: String, text: String, time: Long): Boolean {
        return try {
            val o = JSONObject()
            o.put("p", pkg)
            o.put("ti", title)
            o.put("tx", text)
            o.put("t", time)
            val blob = seal(o.toString().toByteArray(Charsets.UTF_8))
            val now = System.currentTimeMillis()
            val rand = SecureRandom().nextInt(Int.MAX_VALUE)
            val name = "${now}_$rand"
            val tmp = File(dir(ctx), "$name.tmp")
            tmp.writeBytes(blob)
            val ok = tmp.renameTo(File(dir(ctx), "$name$EXT"))
            if (!ok) tmp.delete()
            purge(ctx)
            ok
        } catch (e: Exception) {
            false
        }
    }

    /** Borra lo de más de 7 días y recorta a [MAX] (borra lo más viejo). */
    @Synchronized
    fun purge(ctx: Context) {
        try {
            val limit = System.currentTimeMillis() - TTL_MS
            val all = files(ctx)
            for (f in all) if (stamp(f) < limit) f.delete()
            val rest = files(ctx)
            if (rest.size > MAX) rest.take(rest.size - MAX).forEach { it.delete() }
            // Restos de escrituras interrumpidas.
            dir(ctx).listFiles { f -> f.name.endsWith(".tmp") }?.forEach { it.delete() }
        } catch (e: Exception) {
            // Nada que hacer.
        }
    }

    /** Descifra todo lo pendiente. Lo que no se pueda leer se borra. */
    @Synchronized
    fun peek(ctx: Context): List<Item> {
        purge(ctx)
        val out = ArrayList<Item>()
        for (f in files(ctx)) {
            try {
                val o = JSONObject(String(open(f.readBytes()), Charsets.UTF_8))
                out.add(
                    Item(
                        f.name.removeSuffix(EXT),
                        o.getString("p"),
                        o.optString("ti", ""),
                        o.optString("tx", ""),
                        o.optLong("t", 0L),
                    ),
                )
            } catch (e: Exception) {
                f.delete()
            }
        }
        return out
    }

    /** Quita de la cola lo que ya se procesó. */
    @Synchronized
    fun ack(ctx: Context, ids: List<String>) {
        for (id in ids) {
            if (id.contains('/') || id.contains('\\') || id.contains("..")) continue
            File(dir(ctx), "$id$EXT").delete()
        }
    }

    @Synchronized
    fun count(ctx: Context): Int {
        purge(ctx)
        return files(ctx).size
    }

    @Synchronized
    fun clear(ctx: Context) {
        dir(ctx).listFiles()?.forEach { it.delete() }
    }
}
