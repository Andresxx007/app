package bo.jose.bitacora.capture

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Estado de la captura automática, guardado en `noBackupFilesDir` (nunca entra
 * en respaldos). Solo guarda: si está activada, los paquetes que el usuario
 * marcó, los nombres de paquete de las apps que ya publicaron una notificación
 * y dos marcas de tiempo. Jamás guarda el contenido de una notificación.
 */
object CaptureStore {
    private const val FILE = "capture_state.json"
    private const val MAX_SEEN = 150
    private const val EVENT_WRITE_EVERY_MS = 60_000L

    private class Seen(var label: String?, var last: Long)

    private var file: File? = null
    private var enabled = false
    private val selected = LinkedHashSet<String>()
    private val seen = LinkedHashMap<String, Seen>()
    private var lastEventAt = 0L
    private var lastConnectedAt = 0L
    private var lastEventWritten = 0L

    @Synchronized
    private fun ensure(ctx: Context) {
        if (file != null) return
        val f = File(ctx.applicationContext.noBackupFilesDir, FILE)
        file = f
        if (!f.exists()) return
        try {
            val o = JSONObject(f.readText(Charsets.UTF_8))
            enabled = o.optBoolean("enabled", false)
            lastEventAt = o.optLong("lastEventAt", 0L)
            lastConnectedAt = o.optLong("lastConnectedAt", 0L)
            lastEventWritten = lastEventAt
            o.optJSONArray("selected")?.let { a ->
                for (i in 0 until a.length()) selected.add(a.getString(i))
            }
            o.optJSONArray("seen")?.let { a ->
                for (i in 0 until a.length()) {
                    val s = a.getJSONObject(i)
                    seen[s.getString("p")] = Seen(
                        if (s.isNull("l")) null else s.getString("l"),
                        s.optLong("t", 0L),
                    )
                }
            }
        } catch (e: Exception) {
            // Archivo dañado: se empieza de cero (todo apagado).
            enabled = false
            selected.clear()
            seen.clear()
        }
    }

    private fun save() {
        val f = file ?: return
        try {
            val o = JSONObject()
            o.put("enabled", enabled)
            o.put("lastEventAt", lastEventAt)
            o.put("lastConnectedAt", lastConnectedAt)
            o.put("selected", JSONArray(selected.toList()))
            val arr = JSONArray()
            for ((p, s) in seen) {
                val e = JSONObject()
                e.put("p", p)
                e.put("l", s.label ?: JSONObject.NULL)
                e.put("t", s.last)
                arr.put(e)
            }
            o.put("seen", arr)
            val tmp = File(f.parentFile, "$FILE.tmp")
            tmp.writeText(o.toString(), Charsets.UTF_8)
            if (!tmp.renameTo(f)) {
                f.delete()
                tmp.renameTo(f)
            }
        } catch (e: Exception) {
            // Sin disco no hay estado; la captura queda como estaba.
        }
    }

    @Synchronized
    fun isEnabled(ctx: Context): Boolean {
        ensure(ctx)
        return enabled
    }

    /** Apagar borra TODO: marcas, lista de apps vistas y estado. */
    @Synchronized
    fun setEnabled(ctx: Context, value: Boolean) {
        ensure(ctx)
        enabled = value
        if (!value) {
            selected.clear()
            seen.clear()
            lastEventAt = 0L
            lastEventWritten = 0L
        }
        save()
    }

    @Synchronized
    fun isSelected(ctx: Context, pkg: String): Boolean {
        ensure(ctx)
        return selected.contains(pkg)
    }

    @Synchronized
    fun setSelected(ctx: Context, pkg: String, value: Boolean) {
        ensure(ctx)
        if (value) selected.add(pkg) else selected.remove(pkg)
        save()
    }

    @Synchronized
    fun selectedCount(ctx: Context): Int {
        ensure(ctx)
        return selected.size
    }

    /** Anota que esta app publicó algo. Guarda solo paquete, nombre y hora. */
    @Synchronized
    fun noteSeen(ctx: Context, pkg: String, label: String?, now: Long) {
        ensure(ctx)
        val prev = seen[pkg]
        var dirty = false
        if (prev == null) {
            seen[pkg] = Seen(label, now)
            dirty = true
            while (seen.size > MAX_SEEN) {
                val oldest = seen.entries.minByOrNull { it.value.last }?.key ?: break
                seen.remove(oldest)
            }
        } else {
            if (prev.label == null && label != null) {
                prev.label = label
                dirty = true
            }
            if (now - prev.last > EVENT_WRITE_EVERY_MS) {
                prev.last = now
                dirty = true
            }
        }
        lastEventAt = now
        if (dirty || now - lastEventWritten > EVENT_WRITE_EVERY_MS) {
            lastEventWritten = now
            save()
        }
    }

    @Synchronized
    fun hasLabel(ctx: Context, pkg: String): Boolean {
        ensure(ctx)
        return seen[pkg]?.label != null
    }

    @Synchronized
    fun markConnected(ctx: Context, now: Long) {
        ensure(ctx)
        lastConnectedAt = now
        save()
    }

    /** (paquete, nombre o nulo, última vez, marcada), la más reciente primero. */
    @Synchronized
    fun seenList(ctx: Context): List<Map<String, Any?>> {
        ensure(ctx)
        val out = ArrayList<Map<String, Any?>>()
        val all = LinkedHashMap<String, Seen>(seen)
        // Una app marcada que aún no vuelve a publicar sigue en la lista.
        for (p in selected) if (!all.containsKey(p)) all[p] = Seen(null, 0L)
        for ((p, s) in all.entries.sortedByDescending { it.value.last }) {
            out.add(
                mapOf(
                    "package" to p,
                    "label" to s.label,
                    "lastSeen" to s.last,
                    "selected" to selected.contains(p),
                ),
            )
        }
        return out
    }

    @Synchronized
    fun lastEventAt(ctx: Context): Long {
        ensure(ctx)
        return lastEventAt
    }

    @Synchronized
    fun lastConnectedAt(ctx: Context): Long {
        ensure(ctx)
        return lastConnectedAt
    }
}
