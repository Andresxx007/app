package bo.jose.bitacora

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings

/** Abre pantallas del sistema que HyperOS exige para que la captura siga viva. */
object SystemSettings {

    fun start(ctx: Context, intent: Intent): Boolean {
        return try {
            ctx.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun appDetails(ctx: Context) = Intent(
        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
        Uri.parse("package:${ctx.packageName}"),
    )

    /** «Inicio automático» de Xiaomi; si no existe, la ficha de la app. */
    fun openAutostart(ctx: Context): Boolean {
        val xiaomi = listOf(
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            ),
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.appmanager.ApplicationsDetailsActivity",
            ),
        )
        for (cn in xiaomi) {
            val intent = Intent().setComponent(cn)
                .putExtra("package_name", ctx.packageName)
                .putExtra("package_label", "Bitácora")
            if (start(ctx, intent)) return true
        }
        return start(ctx, appDetails(ctx))
    }

    /** Batería sin restricciones; si el teléfono no lo deja, la ficha de la app. */
    fun openBattery(ctx: Context): Boolean {
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
        if (!pm.isIgnoringBatteryOptimizations(ctx.packageName)) {
            val ask = Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:${ctx.packageName}"),
            )
            if (start(ctx, ask)) return true
        }
        return start(ctx, appDetails(ctx))
    }
}
