package bo.jose.bitacora.capture

import android.app.Notification
import android.content.pm.ApplicationInfo
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Lee las notificaciones SOLO si el usuario dio el acceso especial a
 * notificaciones y activó la captura. Solo procesa las apps que marcó, ignora
 * las de Bitácora y las que no son un aviso de verdad (resúmenes de grupo,
 * en curso y servicios en primer plano). No usa la red.
 */
class CaptureListenerService : NotificationListenerService() {

    override fun onListenerConnected() {
        connected = true
        try {
            CaptureStore.markConnected(applicationContext, System.currentTimeMillis())
            CaptureQueue.purge(applicationContext)
        } catch (e: Throwable) {
            // Nunca tumbar el servicio por un fallo de disco.
        }
    }

    override fun onListenerDisconnected() {
        connected = false
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        try {
            handle(sbn ?: return)
        } catch (e: Throwable) {
            // Una notificación rara no puede tumbar el servicio.
        }
    }

    private fun handle(sbn: StatusBarNotification) {
        val ctx = applicationContext
        val pkg = sbn.packageName ?: return
        if (pkg == ctx.packageName) return
        if (!CaptureStore.isEnabled(ctx)) return

        val n = sbn.notification ?: return
        val flags = n.flags
        if (flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (flags and Notification.FLAG_ONGOING_EVENT != 0) return
        if (flags and Notification.FLAG_FOREGROUND_SERVICE != 0) return

        val now = System.currentTimeMillis()
        val label = if (CaptureStore.hasLabel(ctx, pkg)) null else labelOf(pkg, n)
        CaptureStore.noteSeen(ctx, pkg, label, now)
        if (!CaptureStore.isSelected(ctx, pkg)) return

        val extras = n.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
        val titleBig = extras.getCharSequence(Notification.EXTRA_TITLE_BIG)?.toString()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()

        CaptureDiagnostics.record(now, pkg, title, titleBig, text, bigText, n.category)

        // Título grande si existe; texto expandido si existe.
        val useTitle = (titleBig?.takeIf { it.isNotBlank() } ?: title ?: "").trim()
        val useText = (bigText?.takeIf { it.isNotBlank() } ?: text ?: "").trim()
        if (useTitle.isEmpty() && useText.isEmpty()) return
        CaptureQueue.add(ctx, pkg, useTitle, useText, sbn.postTime)
    }

    /** Nombre visible de la app, o nulo si Android no deja resolverlo. */
    @Suppress("DEPRECATION")
    private fun labelOf(pkg: String, n: Notification): String? {
        val pm = applicationContext.packageManager
        try {
            val info = n.extras?.getParcelable<ApplicationInfo>("android.appInfo")
            if (info != null) {
                val l = pm.getApplicationLabel(info).toString()
                if (l.isNotBlank()) return l
            }
        } catch (e: Throwable) {
            // Sigue con el otro camino.
        }
        return try {
            pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
                .takeIf { it.isNotBlank() }
        } catch (e: Throwable) {
            null
        }
    }

    companion object {
        /** El servicio vive en el mismo proceso que la app; sirve para el estado. */
        @Volatile
        var connected: Boolean = false
    }
}
