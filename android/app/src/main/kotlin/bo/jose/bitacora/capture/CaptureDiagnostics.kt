package bo.jose.bitacora.capture

/**
 * Modo diagnóstico: guarda SOLO EN MEMORIA lo que publican las apps que el
 * usuario marcó, para poder ver cómo llegan los campos de cada notificación.
 *
 * - Apagado por defecto.
 * - Nada va a disco: si el proceso muere, se pierde.
 * - Se apaga solo a los 30 minutos, al cerrar la app y al desactivar la captura.
 */
object CaptureDiagnostics {
    const val DURATION_MS = 30L * 60 * 1000
    private const val MAX_ENTRIES = 60

    private var until = 0L
    private val entries = ArrayList<Map<String, Any?>>()

    @Synchronized
    fun start(now: Long) {
        entries.clear()
        until = now + DURATION_MS
    }

    @Synchronized
    fun stop() {
        until = 0L
        entries.clear()
    }

    @Synchronized
    fun isOn(now: Long): Boolean {
        if (until == 0L) return false
        if (now >= until) {
            stop()
            return false
        }
        return true
    }

    @Synchronized
    fun secondsLeft(now: Long): Int =
        if (isOn(now)) ((until - now) / 1000).toInt() else 0

    @Synchronized
    fun record(
        now: Long,
        pkg: String,
        title: String?,
        titleBig: String?,
        text: String?,
        bigText: String?,
        category: String?,
    ) {
        if (!isOn(now)) return
        entries.add(
            mapOf(
                "package" to pkg,
                "title" to title,
                "titleBig" to titleBig,
                "text" to text,
                "bigText" to bigText,
                "category" to category,
                "at" to now,
            ),
        )
        while (entries.size > MAX_ENTRIES) entries.removeAt(0)
    }

    @Synchronized
    fun snapshot(now: Long): List<Map<String, Any?>> =
        if (isOn(now)) ArrayList(entries) else emptyList()
}
