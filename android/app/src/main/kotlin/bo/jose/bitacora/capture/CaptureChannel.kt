package bo.jose.bitacora.capture

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Settings
import android.service.notification.NotificationListenerService
import bo.jose.bitacora.SystemSettings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Puente entre la pantalla «Captura automática» (Dart) y el servicio nativo. */
object CaptureChannel {
    const val NAME = "bo.jose.bitacora/capture"

    fun register(messenger: BinaryMessenger, ctx: Context) {
        val app = ctx.applicationContext
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "status" -> result.success(status(app))
                    "setEnabled" -> {
                        val on = call.argument<Boolean>("enabled") ?: false
                        CaptureStore.setEnabled(app, on)
                        if (!on) {
                            // Desactivar borra cola, marcas, lista y diagnóstico.
                            CaptureQueue.clear(app)
                            CaptureDiagnostics.stop()
                        }
                        result.success(true)
                    }
                    "openSettings" -> result.success(openSettings(app))
                    "rebind" -> result.success(rebind(app))
                    "openAutostart" -> result.success(SystemSettings.openAutostart(app))
                    "openBattery" -> result.success(SystemSettings.openBattery(app))
                    "seenApps" -> result.success(CaptureStore.seenList(app))
                    "setSelected" -> {
                        val pkg = call.argument<String>("package")
                        if (pkg.isNullOrBlank()) {
                            result.error("bad_args", "Falta el paquete", null)
                        } else {
                            CaptureStore.setSelected(
                                app,
                                pkg,
                                call.argument<Boolean>("selected") ?: false,
                            )
                            result.success(true)
                        }
                    }
                    "peekQueue" -> {
                        // Solo si el usuario tiene la captura activada.
                        val items = if (CaptureStore.isEnabled(app)) CaptureQueue.peek(app) else emptyList()
                        result.success(
                            items.map {
                                mapOf(
                                    "id" to it.id,
                                    "package" to it.pkg,
                                    "title" to it.title,
                                    "text" to it.text,
                                    "time" to it.time,
                                )
                            },
                        )
                    }
                    "ackQueue" -> {
                        val ids = call.argument<List<String>>("ids") ?: emptyList()
                        CaptureQueue.ack(app, ids)
                        result.success(true)
                    }
                    "diagnosticStart" -> {
                        CaptureDiagnostics.start(System.currentTimeMillis())
                        result.success(true)
                    }
                    "diagnosticStop" -> {
                        CaptureDiagnostics.stop()
                        result.success(true)
                    }
                    "diagnosticEntries" ->
                        result.success(CaptureDiagnostics.snapshot(System.currentTimeMillis()))
                    else -> result.notImplemented()
                }
            } catch (e: Throwable) {
                result.error("capture_error", "No se pudo completar la acción", null)
            }
        }
    }

    private fun component(ctx: Context) =
        ComponentName(ctx, CaptureListenerService::class.java)

    /** ¿El usuario dio el acceso especial a notificaciones a Bitácora? */
    fun permissionGranted(ctx: Context): Boolean {
        val flat = Settings.Secure.getString(
            ctx.contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        return flat.split(":").any {
            ComponentName.unflattenFromString(it)?.packageName == ctx.packageName
        }
    }

    private fun status(ctx: Context): Map<String, Any?> {
        val now = System.currentTimeMillis()
        return mapOf(
            "permission" to permissionGranted(ctx),
            "enabled" to CaptureStore.isEnabled(ctx),
            "connected" to CaptureListenerService.connected,
            "queued" to CaptureQueue.peek(ctx).size,
            "selected" to CaptureStore.selectedCount(ctx),
            "lastEventAt" to CaptureStore.lastEventAt(ctx),
            "lastConnectedAt" to CaptureStore.lastConnectedAt(ctx),
            "diagnosticOn" to CaptureDiagnostics.isOn(now),
            "diagnosticSecondsLeft" to CaptureDiagnostics.secondsLeft(now),
        )
    }

    /**
     * `requestRebind` solo reconecta un servicio que la app desconectó con
     * `requestUnbind`; si fue el sistema (Xiaomi lo hace al cerrar la app), no
     * hace nada. Apagar y prender el componente obliga a Android a soltarlo y
     * volver a conectarlo sin quitar el acceso que dio el usuario.
     */
    private fun rebind(ctx: Context): Boolean {
        if (!permissionGranted(ctx)) return false
        val cn = component(ctx)
        val pm = ctx.packageManager
        try {
            pm.setComponentEnabledSetting(
                cn,
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
            pm.setComponentEnabledSetting(
                cn,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
        } catch (e: Exception) {
            // Sigue con el pedido normal.
        }
        return try {
            NotificationListenerService.requestRebind(cn)
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun openSettings(ctx: Context): Boolean =
        SystemSettings.start(ctx, Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
}
