package bo.jose.bitacora

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.Settings
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
import bo.jose.bitacora.capture.CaptureChannel
import bo.jose.bitacora.capture.CaptureDiagnostics
import bo.jose.bitacora.groups.GroupPackageChannel
import bo.jose.bitacora.receipts.ReceiptChannel
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "bo.jose.bitacora/secure_screen"
    private val backupChannelName = "bo.jose.bitacora/backup_folder"

    /** Resultado pendiente del selector de carpetas (SAF). */
    private var pendingPick: MethodChannel.Result? = null

    private val pickFolder =
        registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
            val result = pendingPick
            pendingPick = null
            if (result == null) return@registerForActivityResult
            if (uri == null) {
                result.success(null)
                return@registerForActivityResult
            }
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
                result.success(mapOf("uri" to uri.toString(), "name" to folderName(uri)))
            } catch (e: Exception) {
                result.error("saf_permission", "No se pudo guardar el permiso de la carpeta", null)
            }
        }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        CaptureChannel.register(flutterEngine.dartExecutor.binaryMessenger, this)
        ReceiptChannel.register(flutterEngine.dartExecutor.binaryMessenger)
        GroupPackageChannel.register(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enable" -> {
                        window.setFlags(
                            WindowManager.LayoutParams.FLAG_SECURE,
                            WindowManager.LayoutParams.FLAG_SECURE,
                        )
                        result.success(true)
                    }
                    "disable" -> {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(true)
                    }
                    "moveToBack" -> result.success(moveTaskToBack(true))
                    "isDeviceLocked" -> {
                        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                        result.success(km.isKeyguardLocked)
                    }
                    "canUseFullScreen" -> {
                        if (Build.VERSION.SDK_INT >= 34) {
                            val nm = getSystemService(NotificationManager::class.java)
                            result.success(nm.canUseFullScreenIntent())
                        } else {
                            result.success(true)
                        }
                    }
                    "openFullScreenSettings" -> {
                        try {
                            val intent = if (Build.VERSION.SDK_INT >= 34) {
                                Intent(
                                    Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                    Uri.parse("package:$packageName"),
                                )
                            } else {
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.parse("package:$packageName"),
                                )
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, backupChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickFolder" -> {
                        if (pendingPick != null) {
                            result.error("busy", "Ya hay un selector abierto", null)
                        } else {
                            pendingPick = result
                            pickFolder.launch(null)
                        }
                    }
                    "canWrite" -> runIo(result) {
                        val uri = Uri.parse(call.argument<String>("uri") ?: "")
                        contentResolver.persistedUriPermissions.any {
                            it.uri == uri && it.isWritePermission
                        }
                    }
                    "writeFile" -> runIo(result) {
                        val tree = Uri.parse(call.argument<String>("uri") ?: "")
                        val name = call.argument<String>("name") ?: throw IllegalArgumentException("name")
                        val source = File(call.argument<String>("source") ?: throw IllegalArgumentException("source"))
                        val parent = DocumentsContract.buildDocumentUriUsingTree(
                            tree,
                            DocumentsContract.getTreeDocumentId(tree),
                        )
                        val doc = DocumentsContract.createDocument(
                            contentResolver,
                            parent,
                            "application/octet-stream",
                            name,
                        ) ?: throw IllegalStateException("No se pudo crear el archivo")
                        contentResolver.openOutputStream(doc, "w").use { out ->
                            if (out == null) throw IllegalStateException("Sin salida")
                            source.inputStream().use { it.copyTo(out) }
                        }
                        true
                    }
                    "listFiles" -> runIo(result) {
                        val tree = Uri.parse(call.argument<String>("uri") ?: "")
                        val children = DocumentsContract.buildChildDocumentsUriUsingTree(
                            tree,
                            DocumentsContract.getTreeDocumentId(tree),
                        )
                        val out = ArrayList<Map<String, Any>>()
                        contentResolver.query(
                            children,
                            arrayOf(
                                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                                DocumentsContract.Document.COLUMN_LAST_MODIFIED,
                            ),
                            null,
                            null,
                            null,
                        )?.use { c ->
                            while (c.moveToNext()) {
                                val docId = c.getString(0)
                                out.add(
                                    mapOf(
                                        "uri" to DocumentsContract
                                            .buildDocumentUriUsingTree(tree, docId)
                                            .toString(),
                                        "name" to (c.getString(1) ?: ""),
                                        "modified" to c.getLong(2),
                                    ),
                                )
                            }
                        }
                        out
                    }
                    "deleteFile" -> runIo(result) {
                        val uri = Uri.parse(call.argument<String>("uri") ?: "")
                        DocumentsContract.deleteDocument(contentResolver, uri)
                    }
                    "copyToLocal" -> runIo(result) {
                        val uri = Uri.parse(call.argument<String>("uri") ?: "")
                        val dest = File(call.argument<String>("dest") ?: throw IllegalArgumentException("dest"))
                        contentResolver.openInputStream(uri).use { input ->
                            if (input == null) throw IllegalStateException("Sin entrada")
                            dest.outputStream().use { input.copyTo(it) }
                        }
                        true
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        // Cerrar la app apaga el modo diagnóstico (solo vive en memoria).
        if (isFinishing) CaptureDiagnostics.stop()
        super.onDestroy()
    }

    /** Nombre legible de la carpeta elegida. */
    private fun folderName(tree: Uri): String {
        return try {
            val doc = DocumentsContract.buildDocumentUriUsingTree(
                tree,
                DocumentsContract.getTreeDocumentId(tree),
            )
            contentResolver.query(
                doc,
                arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { c -> if (c.moveToFirst()) c.getString(0) else null } ?: "Carpeta elegida"
        } catch (e: Exception) {
            "Carpeta elegida"
        }
    }

    /** Ejecuta trabajo de disco fuera del hilo principal y responde en él. */
    private fun runIo(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("saf_error", e.message, null) }
            }
        }.start()
    }
}
