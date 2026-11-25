# Revisión de Bitácora — hallazgos y plan de trabajo

Estado revisado: versión `1.3.2+15`, zip del 20-nov-2026 (89 archivos Dart, ~19.700 líneas sin código generado).
Lee primero `AGENTS.md`. Este archivo es la lista de tareas.

## Alcance y límites de esta revisión (honestidad)

- **No compilé ni ejecuté la app.** No hay Flutter en mi entorno. Todo sale de leer el código. Los fragmentos de código de abajo son **propuestas sin probar**: Cursor debe adaptarlos a los nombres reales de `database.g.dart` y probarlos.
- **Leí completo:** seguridad (`core/security/*`), base de datos y cifrado, respaldo, arranque, router, tema, proveedores, avisos, alarmas, voz (servicio), repositorios de finanzas, préstamos, agenda y búsqueda (parcial), Manifest, Gradle, ProGuard, y las pantallas de movimientos, respaldo, error de base de datos, shell y splash.
- **Solo revisé por búsquedas (no línea a línea):** `resumen_screen`, `bank_card`, `dictafono_screen`, `inversiones_*`, `reportes_screen`, `compras_screen`, `presupuestos_screen`, `agenda_screen`, `mi_cuenta_screen`, `investment_repository`, `budget_purchase_repository`, `notes_repository`. Pueden esconder más problemas de rendimiento o de color fijo.
- Dos puntos que marqué **"verificar"** dependen de comportamiento de librerías que no pude probar. Están indicados.

---

## 0. Resumen en 10 líneas

1. La base es **buena**: cifrado SQLCipher, PBKDF2 con sal, bloqueo escalonado, `allowBackup=false`, dinero en centavos, fechas UTC, restauración con copia de seguridad previa.
2. Hay **2 fallos que pueden costarte datos**: el respaldo sale **sin cifrar**, y la **restauración probablemente falla** con respaldos de la versión actual (T1, T2).
3. Hay **1 fallo que puede hacer que una alarma no suene**: los IDs de alarma de eventos vecinos se pisan (T4).
4. El APK de release se **firma con la llave de debug sin avisar** si falta `key.properties` (T3).
5. La pantalla "Movimientos" **solo muestra los últimos 20** y no se puede editar ni borrar un movimiento (T6).
6. Los saldos se calculan **trayendo todos los movimientos a Dart**: se vuelve lento al crecer. No hay **índices** (T8, T9).
7. El **modo oscuro está desactivado** aunque el tema lo soporta; hay 141 `Colors.white` y 124 colores fijos sueltos (T18).
8. Las **fuentes se descargan de internet** en ejecución, en una app que se dice offline (T11).
9. `flutter_secure_storage` v9 usa un backend **deprecado** y `sqlcipher_flutter_libs` está **fuera de mantenimiento**; hay que planificar la migración (T12, T13).
10. **Cero pruebas reales** y sin CI (T20).

---

## 1. Lo que está bien (no tocar sin motivo)

| Qué | Dónde |
|---|---|
| PBKDF2-HMAC-SHA256 con sal aleatoria, comparación en tiempo constante, trabajo "dummy" si el usuario no existe | `crypto_kdf.dart`, `user_auth_service.dart` |
| El identificador del algoritmo guarda las iteraciones y permite migrar hashes viejos al entrar | `pin_service.dart`, `user_auth_service.dart` |
| Bloqueo escalonado tras 5 fallos (30 s → 30 min) | ídem |
| Clave de la base aleatoria de 256 bits en Keystore, separada de la contraseña | `db_key_service.dart` |
| Si la clave se pierde, **no** crea una base vacía encima: muestra pantalla de recuperación | `open_encrypted_database.dart`, `db_error_screen.dart` |
| `allowBackup=false` + reglas que excluyen todo del backup de Android | Manifest, `res/xml/*` |
| `FLAG_SECURE` activo por defecto (oculta capturas y vista previa en recientes) | `secure_screen.dart`, `MainActivity.kt` |
| HTTP en claro bloqueado | `network_security_config.xml` |
| R8/minify + shrinkResources en release | `build.gradle.kts` |
| Restauración con staging, validación previa, copia de seguridad y rollback | `backup_service.dart` |
| Catálogo de iconos constante (compatible con tree-shaking de iconos) | `category_icons.dart` |
| Migraciones Drift incrementales | `database.dart` |
| `key.properties`, `*.jks` en `.gitignore`; existe `key.properties.example` | `.gitignore` |

---

## 2. Hallazgos y tareas

Severidad: 🔴 alta (pérdida de datos / fallo de alarma / seguridad real) · 🟠 media · 🟡 baja.

### Bloque A — Datos y fiabilidad (hacer primero)

#### T1 🔴 El respaldo "portable" sale en claro y el temporal queda en el teléfono
- **Dónde:** `core/db/open_encrypted_database.dart` → `exportPlaintextCopy`; `core/backup/backup_service.dart` → `exportAndShare`.
- **Problema:** `sqlcipher_export` deja **todas tus finanzas sin cifrar** en un `.db` que luego compartes (Drive, WhatsApp, correo). Además `out` queda en la caché y **no se borra** después de compartir.
- **Arreglo (sin dependencias nuevas):** exportar con SQLCipher usando una **contraseña de respaldo** que elige el usuario. El respaldo queda cifrado (AES-256, PBKDF2 de SQLCipher) y sigue siendo portable a otro teléfono.

```dart
// open_encrypted_database.dart  (PROPUESTA sin probar)
Future<void> exportWithPassphrase({
  required String deviceKey,
  required String passphrase,
  required String destPath,
}) async {
  final src = await encryptedDbFile();
  final db = await openEncryptedRaw(src.path, deviceKey);
  try {
    final dest = File(destPath);
    if (await dest.exists()) await dest.delete();
    db.execute("ATTACH DATABASE '${_escape(destPath)}' AS backup "
        "KEY '${_escape(passphrase)}'");
    db.execute("SELECT sqlcipher_export('backup')");
    final v = db.select('PRAGMA main.user_version;').first.values.first as int;
    db.execute('PRAGMA backup.user_version = $v'); // ver T2
    db.execute('DETACH DATABASE backup');
  } finally {
    db.dispose();
  }
}
```

- **Importar:** pedir la contraseña, abrir el archivo con ella, validar (`user_version`, `PRAGMA integrity_check`, `PRAGMA foreign_key_check`), y recién entonces `sqlcipher_export` hacia el staging cifrado con la clave del dispositivo. Mantener staging + safety + rollback que ya existen.
- **UI:** en `respaldo_screen.dart` pedir contraseña (mín. 10 caracteres, indicador de fuerza, confirmación) y avisar: *"Si olvidas esta contraseña, el respaldo no se puede abrir."*
- **Limpieza:** en `exportAndShare`, `try { … } finally { await out.delete(); }` después de `SharePlus.share`.
- **Aceptación:** el archivo exportado **no** empieza con `SQLite format 3`; importarlo con contraseña incorrecta falla con mensaje claro; el temporal ya no existe tras compartir.

#### T2 🔴 La restauración probablemente rechaza (o rompe) tus propios respaldos
- **Dónde:** `backup_service.dart` → `maxSupportedSchema = 3` y `_validatePlainSqlite`; `database.dart` → `schemaVersion => 4`.
- **Problema A (seguro):** `maxSupportedSchema` vale 3 y la base está en 4. Si el respaldo conserva `user_version = 4`, se rechaza como "versión más nueva".
- **Problema B (verificar):** según la documentación de SQLCipher que recuerdo, `sqlcipher_export` **no copia `PRAGMA user_version`**. Si es así, el respaldo queda con versión 0 y al abrirlo Drift ejecuta `onCreate` sobre tablas que ya existen y falla. **Probar en un emulador antes de asumir cuál de los dos ocurre.**
- **Arreglo:**
  1. Una sola constante: `AppDatabase.currentSchemaVersion` (`static const int`), usada en `schemaVersion` y en `BackupService`. Borrar `maxSupportedSchema`.
  2. Copiar `user_version` explícitamente al exportar (ya está en el fragmento de T1) y al restaurar.
  3. Test de ida y vuelta (ver T20).
- **Aceptación:** exportar → reinstalar la app → restaurar → mismos saldos, mismos préstamos, misma agenda.

#### T3 🔴 Release firmado con la llave de debug sin avisar
- **Dónde:** `android/app/build.gradle.kts`, bloque `release { signingConfig = … else debug }`.
- **Problema:** si falta `key.properties`, el APK sale firmado con debug y **no se puede actualizar después** con tu llave real sin desinstalar (y perder los datos).
- **Arreglo:** que el build de release **falle** si no hay llave.

```kotlin
// build.gradle.kts  (PROPUESTA sin probar)
gradle.taskGraph.whenReady {
    val releasing = allTasks.any {
        (it.name.startsWith("assemble") || it.name.startsWith("bundle")) &&
            it.name.contains("Release", ignoreCase = true)
    }
    if (releasing && !keystorePropertiesFile.exists()) {
        throw GradleException("Falta android/key.properties: no se firma release con la llave de debug.")
    }
}
// y en buildTypes.release: signingConfig = signingConfigs.getByName("release")
```
- **Aceptación:** `flutter build apk --release` sin `key.properties` falla con ese mensaje; con la llave, instala encima de la versión anterior sin perder datos.
- **Recordatorio:** la llave `.jks` debe estar en **dos lugares** fuera del repo.

#### T4 🔴 Colisión de IDs de alarma: se cancelan o pisan alarmas de otros eventos
- **Dónde:** `core/notifications/alarm_service.dart` → `alarmId(eventId, occurrence) = eventId * 10 + 2 + occurrence`; `scheduleForEvent` programa hasta 14 ocurrencias.
- **Problema:** el evento `e` usa de `e*10+2` a `e*10+15`. El evento `e+1` empieza en `e*10+12`. Las ocurrencias 10–13 de un evento diario **pisan** las 0–3 del siguiente, y `cancelForEvent(e)` **detiene alarmas del vecino**.
- **Arreglo:** `eventId * 100 + occurrence` (ocurrencias < 100). Mover los IDs de prueba (`999002`) a un valor alto fijo (p. ej. `2147483000`). Al actualizar, **cancelar todas las alarmas viejas una vez** (recorrer `Alarm.getAlarms()` y `Alarm.stop(id)`) y reprogramar.
- **Aceptación:** test unitario que verifica que, para eventos 1…500 y ocurrencias 0…13, no hay IDs repetidos entre eventos distintos.

#### T5 🟠 Reprogramación de alarmas: cara, frecuente y con horizonte de solo 14 días
- **Dónde:** `app/app.dart` (`rescheduleAllUpcoming` en **cada** desbloqueo), `agenda_repository.dart`, `alarm_service.dart`, `notification_service.dart`.
- **Problemas:**
  - Cada desbloqueo cancela y reprograma **todo**: por evento ~34 llamadas al plugin. Con 100 eventos son miles de llamadas en el hilo principal, justo cuando abres la app.
  - Solo se programan 14 días. Si no abres la app en 15 días, **dejan de sonar** las repeticiones.
  - `_scheduleSideEffects` llama a `requestPermissions()` **en cada guardado** (puede abrir diálogos del sistema).
- **Arreglo:**
  1. Crear `ReminderScheduler` (interfaz) que reciba `Event` y devuelva el plan. `AgendaRepository` y `LoanRepository` dependen de la interfaz, no de los plugins.
  2. Reprogramar **al guardar/editar/borrar**, y una vez por arranque solo si pasaron más de 12 h (guardar `lastScheduledAt` en `SharedPreferences`). Hacerlo **después del primer frame**.
  3. Ventana móvil: hasta 8 ocurrencias por evento y tope global (~150 entre avisos y alarmas), ordenadas por fecha.
  4. Pedir permisos **una vez** en un onboarding (la pantalla `salud_alarmas_screen` ya existe); en cada guardado solo **consultar** el estado y avisar si falta algo.
- **Aceptación:** abrir la app con 200 eventos no genera trabajo perceptible (<100 ms en el hilo de UI); los permisos no se piden al guardar.

#### T6 🔴 Movimientos: solo los últimos 20, sin editar, sin borrar, sin filtros
- **Dónde:** `movimientos_list_screen.dart` usa `recentTransactionsProvider` (`limit: 20`); `finance_repository.deleteTransaction` **no se usa en ninguna pantalla**.
- **Problemas:** no puedes ver el historial completo ni corregir un error de captura. Además `deleteTransaction(id)` borraría **una sola pata** de una transferencia (queda el otro lado y los saldos no cuadran) y no revierte el `LoanPayment` de un cobro.
- **Arreglo:**
  1. Lista paginada (`limit/offset` o cursor por `date,id`) con filtros: cuenta, categoría, tipo, mes, texto.
  2. Editar y borrar con **deslizar + deshacer**.
  3. Borrar una transferencia = borrar **ambas** filas por `transferGroup`, en una transacción.
  4. Borrar un movimiento de préstamo = borrar también su `LoanPayment` y reabrir el préstamo si corresponde.
  5. `transferGroup` hoy es `DateTime.now().millisecondsSinceEpoch` (puede repetirse). Usar el `id` de la primera pata o una tabla `transfers`.
- **Aceptación:** crear 25 movimientos, ver los 25; borrar una transferencia y comprobar que los dos saldos vuelven; borrar un cobro y ver el préstamo con su saldo anterior.

#### T7 🟠 Permisos y alarmas dentro de una transacción de base de datos
- **Dónde:** `loan_repository.dart` → `createLoan` llama a `_upsertDueEvent` **dentro** de `_db.transaction`, y esa función llama a `requestPermissions()` (diálogo del sistema) y programa alarmas.
- **Problema:** mientras el usuario responde el diálogo, la transacción mantiene bloqueada la base. Si algo falla después de programar, la base hace rollback pero el aviso queda programado.
- **Arreglo:** que la transacción solo escriba SQL y devuelva `eventId`. Programar avisos **después del commit**.
- **Aceptación:** test con un `ReminderScheduler` falso: si el scheduler lanza error, el préstamo igual queda guardado y se reintenta la programación.

#### T7b 🟠 Otros fallos funcionales detectados

| # | Qué | Dónde | Arreglo |
|---|---|---|---|
| a | Preferencias de moneda/tipo de cambio **no se guardan**: vuelven a "BOB / paralelo" al reiniciar | `finanzas/providers.dart` → `FinancePrefsNotifier.build()` | Persistir en `SharedPreferences` (leer en `build`, escribir en los setters) |
| b | Tipos de cambio sembrados (6,96 y 10,00) parecen datos reales | `database.dart` → `_seed`, `fx_service.dart` | En el primer arranque pedir los valores y mostrar "actualizado hace N días" en Resumen |
| c | `Money.parse("1.234")` devuelve 1,23 (usa `double`; el punto se toma como decimal) | `money.dart` | Parser por texto (ver T10) |
| d | Tocar una notificación no abre nada: el `payload` es `event:<id>` pero `initialize` no tiene callback | `notification_service.dart` | `onDidReceiveNotificationResponse` → `go('/agenda/<id>')` |
| e | `FK` sin activar: nada impide borrar una cuenta con movimientos ni un evento con nota | `database.dart` | Ver T9 (`foreign_keys = ON` + `onDelete`) |
| f | El interés de préstamos usa `días ~/ 30` y es simple mensual; no está documentado | `loan_repository.dart` → `loanTotalOwed` | Documentar la regla en el código y en pantalla; test con casos |
| g | `monthSummaryProvider` depende de `recentTransactionsProvider` (últimos 20) solo para refrescarse | `finanzas/providers.dart` | Que `monthSummary` sea un `watch` SQL propio |
| h | Mensajes de error muestran `$e` crudo | varios (`respaldo_screen`, `db_error_screen`) | Mensaje amable + log local |
| i | Voseo ("reintentá") mezclado con tuteo | `providers.dart` | Unificar a tuteo |

---

### Bloque B — Velocidad

Objetivos medibles (en el Poco, modo `--profile`, con datos de prueba de 20 000 movimientos):

| Métrica | Meta |
|---|---|
| Abrir la app hasta ver la pantalla de bloqueo | < 1,5 s |
| Desbloquear y ver Resumen con datos | < 300 ms |
| Scroll de lista de movimientos | sin frames perdidos |
| Cálculo de saldos de todas las cuentas | < 20 ms |

Crear un **sembrador solo para debug** (`kDebugMode`) que genere 20 000 movimientos para medir.

#### T8 🟠 Saldos y listas calculados en Dart sobre todas las filas
- **Dónde:** `finance_repository.dart` → `watchAccountBalances` (`select(transactions).watch()` y `fold` por cada cuenta = O(cuentas × movimientos)); `loan_repository.dart` → `watchLoans` (`select(loanPayments).get()` completo y filtra por préstamo); `watchLoan(id)` observa **todos** los préstamos; `analytics_repository` y `monthSummary` traen todas las filas del mes y suman en Dart.
- **Arreglo:** agregación en SQL.

```dart
// PROPUESTA sin probar. Ajusta nombres de columna a database.g.dart.
Stream<List<AccountBalance>> watchAccountBalances() {
  return _db.customSelect('''
    SELECT a.*,
           a.initial_balance + COALESCE(SUM(
             CASE WHEN t.kind IN ('income','transfer_in','loan_in','invest_in')
                  THEN t.amount ELSE -t.amount END), 0) AS balance
    FROM accounts a
    LEFT JOIN transactions t ON t.account_id = a.id
    WHERE a.archived = 0
    GROUP BY a.id
    ORDER BY a.name COLLATE NOCASE
  ''', readsFrom: {_db.accounts, _db.transactions}).watch().map((rows) => [
        for (final r in rows)
          AccountBalance(
            account: _db.accounts.map(r.data),
            balance: r.read<int>('balance'),
          ),
      ]);
}
```
- Hacer lo mismo para: totales del mes (`SUM … WHERE date BETWEEN … GROUP BY kind, currency`), gasto por categoría, flujo de los últimos meses, pagos por préstamo (`GROUP BY loan_id`), préstamo individual (`WHERE id = ?`).
- **Aceptación:** con 20 000 movimientos, `watchAccountBalances` emite en < 20 ms y no vuelve a emitir si cambia una cuenta ajena.

#### T9 🟠 Índices, WAL y claves foráneas
- **Dónde:** `database.dart`, `open_encrypted_database.dart`.
- **Problema:** ninguna tabla tiene índices; `foreign_keys` no está activado; el modo de diario es el predeterminado (el respaldo ya hace `wal_checkpoint`, lo que sugiere que se esperaba WAL).
- **Arreglo (propuesta):**

```dart
// database.dart
static const int currentSchemaVersion = 5;
@override int get schemaVersion => currentSchemaVersion;

// migration:
onCreate: (m) async { await m.createAll(); await _createIndexes(); await _seed(); },
onUpgrade: (m, from, to) async { /* …lo existente… */ if (from < 5) await _createIndexes(); },
beforeOpen: (d) async { await customStatement('PRAGMA foreign_keys = ON'); },

Future<void> _createIndexes() async {
  const sql = [
    'CREATE INDEX IF NOT EXISTS idx_tx_account_date ON transactions(account_id, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_tx_date ON transactions(date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_tx_category_date ON transactions(category_id, date)',
    'CREATE INDEX IF NOT EXISTS idx_tx_loan ON transactions(loan_id)',
    'CREATE INDEX IF NOT EXISTS idx_tx_transfer ON transactions(transfer_group)',
    'CREATE INDEX IF NOT EXISTS idx_loanpay_loan ON loan_payments(loan_id)',
    'CREATE INDEX IF NOT EXISTS idx_events_start ON events(start)',
    'CREATE INDEX IF NOT EXISTS idx_events_source ON events(source_type, source_id)',
    'CREATE INDEX IF NOT EXISTS idx_budgets_month ON budgets(month, category_id)',
    'CREATE INDEX IF NOT EXISTS idx_valuations_inv ON investment_valuations(investment_id, date)',
  ];
  for (final s in sql) { await customStatement(s); }
}
```
```dart
// open_encrypted_database.dart → NativeDatabase.createInBackground(..., setup: (rawDb) {
//   applyCipherKey(rawDb, key);
//   rawDb.execute('PRAGMA journal_mode = WAL');
//   rawDb.execute('PRAGMA synchronous = NORMAL');
// })
```
- **Cuidado con las claves foráneas:** antes de activarlas, ejecutar `PRAGMA foreign_key_check` sobre la base real y corregir huérfanos. Añadir `onDelete: KeyAction.setNull` a `Notes.eventId` y `Transactions.categoryId`/`loanId`/`investmentId` donde corresponda.
- **Aceptación:** `EXPLAIN QUERY PLAN` de las consultas principales usa índices; migración 4→5 probada con una base real.

#### T10 🟡 Parser de dinero sin `double`
- **Dónde:** `money.dart` → `parse`, `parseRateE4`, `usdToBob`, `bobToUsd`.
- **Problema:** `(double.parse(t) * 100).round()` y `usdCents * rateE4 / 10000` usan coma flotante; en Bolivia `1.234` suele significar 1 234 (punto de miles).
- **Arreglo:** parsear por texto: quitar símbolos, decidir el separador decimal por el **último** `,` o `.`; si hay un solo `.` seguido de exactamente 3 dígitos, tratarlo como miles; truncar/redondear a 2 decimales; armar centavos con enteros. Conversión con aritmética entera y redondeo medio hacia arriba (cuidando negativos).
- **Tests mínimos:** `"182,40"→18240`, `"1.234,56"→123456`, `"1.234"→123400`, `"0,29"→29`, `"1,005"→101` (según regla elegida), `""→0`, `"abc"`→error controlado.

#### T10b 🟠 Arranque más rápido
- **Dónde:** `main.dart`.
- **Problema:** antes de `runApp` espera en serie `initializeDateFormatting`, `SecureScreen`, `NotificationService.init` y `AlarmService.init`. Nada se ve hasta que termina todo. Además el `bootstrap` abre la base (con la derivación de clave de SQLCipher) en el primer frame de splash.
- **Arreglo:**
  1. `runApp` cuanto antes; el resto en `Future.wait` desde el splash. Mantener el `AlarmService` listo antes de `findRinging` (la alarma tiene prioridad).
  2. **Clave binaria para SQLCipher:** hoy `PRAGMA key = '<texto base64>'` obliga a SQLCipher a derivar la clave (PBKDF2 de 256 000 iteraciones) **en cada apertura**. Como tu clave ya es aleatoria de 256 bits, usa el formato crudo `PRAGMA key = "x'<64 hex>'"`: igual de seguro y abre más rápido. Requiere un `PRAGMA rekey` una sola vez: **probarlo con respaldo hecho** (ver sección 3).
  3. Mover PBKDF2 de contraseña/PIN a un `Isolate.run` (hoy corre en el hilo de UI en Dart puro; mide cuánto tarda en el Poco: si pasa de ~100 ms se nota).
  4. `ref.watch(authControllerProvider)` completo en Resumen → `ref.watch(authControllerProvider.select((a) => a.displayName))`.

#### T11 🟠 Fuentes descargadas de internet (y permiso INTERNET)
- **Dónde:** `theme.dart` y 22 usos más de `GoogleFonts.*`; no hay `allowRuntimeFetching = false` ni fuentes en `assets`.
- **Problema:** la primera vez (o tras limpiar caché) la app **descarga Manrope y Fraunces de Google**: parpadeo de fuente, retraso, y contradice "100 % offline". Es la razón práctica por la que el Manifest tiene `INTERNET`.
- **Arreglo:**
  1. Descargar los `.ttf` y ponerlos en `assets/google_fonts/` (con los nombres que espera `google_fonts`, p. ej. `Manrope-Regular.ttf`, `Manrope-Bold.ttf`, `Fraunces-SemiBold.ttf`) y declararlos en `pubspec.yaml`.
  2. En `main()`: `GoogleFonts.config.allowRuntimeFetching = false;`.
  3. **Probar quitar `INTERNET`** del Manifest. Si el dictado por voz sigue funcionando, el APK queda **sin acceso a internet por construcción**, que es el mejor argumento de privacidad para esta app. Si el dictado falla, restaurar el permiso y anotar por qué.
- **Aceptación:** con el teléfono en modo avión y caché limpia, la app abre con las fuentes correctas.

#### T11b 🟡 Otros ahorros
- Imágenes: `empty_*.jpg` pesan ~100–157 KB. Convertir a WebP y usar `cacheWidth/cacheHeight`.
- Build: `flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols` (el Poco usa `arm64-v8a`: el APK pesa mucho menos).
- Búsqueda: hoy trae todas las notas/eventos a Dart y filtra. Para miles de notas, usar `LIKE` o FTS5 de SQLCipher.
- Listas: 13 usos de `.map(` en pantallas; revisar que ninguno esté dentro de un `ListView(children: …)` de datos que crezcan.

---

### Bloque C — Seguridad

#### T12 🟠 `flutter_secure_storage` v9 con `encryptedSharedPreferences` (deprecado)
- **Dónde:** `pubspec.yaml` (`^9.2.4`), `AndroidOptions(encryptedSharedPreferences: true)` en `pin_service`, `db_key_service`, `user_auth_service`.
- **Contexto (verificado en pub.dev):** desde la v10 el backend Jetpack Security (`encryptedSharedPreferences`) está deprecado y se migra a cifrados propios (RSA-OAEP + AES-GCM); la v11 elimina el parámetro y la herramienta de migración. **Hay que pasar por la v10 antes de la v11.**
- **Por qué importa:** ahí viven **la clave de la base de datos** y los hashes de acceso. Una migración fallida = clave perdida = base ilegible.
- **Plan:**
  1. Respaldo cifrado exportado y copiado fuera del teléfono (T1 primero).
  2. Rama aparte. Subir a `^10.x` con `AndroidOptions(migrateWithBackup: true)`.
  3. Probar la actualización **sobre una instalación con datos reales** (APK viejo instalado → instalar el nuevo encima → abrir con huella y contraseña → ver saldos).
  4. Recién después, valorar la v11 (quita `encryptedSharedPreferences` del código).
  5. Opcional más adelante: `AndroidOptions.biometric(...)` para atar la clave a la huella.

#### T13 🟠 `sqlcipher_flutter_libs` fuera de mantenimiento
- **Contexto (verificado en pub.dev):** la serie `0.7.0+eol` queda vacía y avisa que desde `sqlite3` 3.x ya no hace falta; la última versión con SQLCipher real es la `0.6.8` (SQLCipher 4.10.0). Tu `pubspec` usa `sqlite3 ^2.9.4` + `sqlcipher_flutter_libs ^0.6.4`.
- **Qué significa:** funciona hoy, pero está en un camino sin futuro. No tiene urgencia de seguridad, sí de planificación.
- **Plan:** **no tocarlo ahora.** Dejar una rama `chore/sqlite3-v3` para cuando Bloques A y B estén listos. Seguir la guía oficial de Drift "actualizar a sqlite3 3.x con SQLCipher" (usa configuración de *build hooks* en `pubspec.yaml`, no una dependencia nueva). Probar apertura de la base cifrada existente y el respaldo antes de aprobar.
- **Mientras tanto:** fijar versiones exactas (`sqlcipher_flutter_libs: 0.6.8`) para que un `pub upgrade` no rompa el cifrado.

#### T14 🟠 El bloqueo por intentos se puede saltar cambiando la hora
- **Dónde:** `pin_service.dart`, `user_auth_service.dart` (`DateTime.now()` para `lock_until`).
- **Problema:** adelantar el reloj del teléfono elimina la espera.
- **Arreglo:** guardar también `lastSeenAt`; si `now < lastSeenAt` (reloj atrasado) o el salto es sospechoso, mantener el bloqueo. Mejor aún: guardar `SystemClock.elapsedRealtime` por canal nativo junto con el `bootCount`. Mínimo viable: la comparación con `lastSeenAt`.

#### T15 🟠 La app se muestra sobre la pantalla de bloqueo durante hasta 30 s
- **Dónde:** Manifest, `MainActivity` con `android:showWhenLocked="true"` y `android:turnScreenOn="true"` **para toda la app**; `app.dart` bloquea solo si pasaron más de 30 s.
- **Problema:** si dejas Bitácora abierta y apagas la pantalla, al volver a encenderla (dentro de los 30 s) se ve **sin desbloquear el teléfono**. Se hizo para que la alarma se vea, pero abarca toda la app.
- **Arreglo (dos pasos):**
  1. Ajuste "Bloquear la app" con opciones: **al instante** / 15 s / 1 min / 5 min (por defecto 15 s). Además bloquear **al instante** si la pantalla se apagó (canal nativo `ACTION_SCREEN_OFF`).
  2. Mejor: mover `showWhenLocked`/`turnScreenOn` a una `AlarmActivity` propia, o activarlos por código solo mientras suena una alarma. Probar con el Poco bloqueado.
- **Aceptación:** pantalla apagada y encendida otra vez → pide huella/contraseña; la alarma sigue apareciendo con el teléfono bloqueado.

#### T16b 🟠 Acceso: contraseña en cada desbloqueo y PIN sin usar
- **Dónde:** `login_screen.dart` pide usuario + contraseña; `pin_service.dart`, `pin_pad.dart` y las pantallas stub (`lock_screen.dart`, `setup_pin_screen.dart`) no se usan para desbloquear.
- **Problema:** escribir usuario y contraseña cada vez empuja a usar contraseñas cortas o a dejar el bloqueo en tiempo largo. Y hay código muerto con lógica de seguridad (más superficie, más confusión para Cursor).
- **Decisión que debes tomar (elige una):**
  - **(A) Recomendada:** **PIN de 6 dígitos + huella** para el uso diario; usuario/contraseña solo para recuperar y para acciones sensibles (cambiar contraseña, exportar respaldo, restaurar). Reutiliza `PinService` y `PinPad`.
  - **(B)** Solo contraseña + huella, y **borrar** `PinService`, `PinPad`, `lock_screen.dart`, `setup_pin_screen.dart`.
- **Nota honesta sobre el modelo:** hoy la contraseña **no** protege el cifrado de la base (la clave está en Keystore, aparte). El bloqueo es una **puerta de acceso a la interfaz**, no cifrado derivado de tu contraseña. Para un teléfono normal es razonable; si quisieras que el cifrado dependa de ti, habría que "envolver" la clave de la base con una clave derivada de la contraseña o atada a la huella (nivel 2, opcional, solo tras T12).

#### T17 🟡 Pequeños ajustes de seguridad

| Qué | Dónde | Arreglo |
|---|---|---|
| Permisos probablemente innecesarios | Manifest | Comprobar si se usan `ACCESS_NOTIFICATION_POLICY` y `USE_FINGERPRINT`; quitar los que no |
| Validar el archivo importado | `backup_service.dart` | `integrity_check`, `foreign_key_check` y lista blanca de tablas esperadas en `sqlite_master` (rechazar triggers/vistas extra) |
| Subir iteraciones PBKDF2 | `crypto_kdf.dart` | OWASP recomienda 600 000 para PBKDF2-SHA256. Hoy 120 000. Subirlo **solo** si se mueve a `Isolate.run`; el hash está en Keystore, así que el riesgo real es bajo. El formato ya lleva las iteraciones en `algoId`, así que se migra al entrar |
| Pantalla `/recuperar` sin autenticación | `router.dart`, `db_error_screen.dart` | Aceptable (solo aparece si la base no abre). Dejar nota |
| Ofuscación | build | `--obfuscate --split-debug-info` |
| Ignorar `android/.kotlin/` | `.gitignore` | Añadir; no estaba en las reglas de `android/.gitignore` |
| Repo público con finanzas personales | GitHub | Valorar hacerlo **privado**; confirmar que no hay respaldos, capturas ni datos reales en el historial |

---

### Bloque D — Diseño y animaciones

#### T18 🟠 Activar el modo oscuro (hoy está desactivado)
- **Dónde:** `app.dart` → `darkTheme: buildTheme(Brightness.light)` y `themeMode: ThemeMode.light`.
- **Problema:** el tema ya tiene ramas oscuras, pero hay **141 `Colors.white`**, **124 `Color(0xFF…)` sueltos fuera de `theme.dart`** y 112 `AppColors.navy` directos en pantallas; además el botón principal usa fondo navy fijo (invisible sobre fondo oscuro).
- **Plan por etapas:**
  1. En `theme.dart` completar los dos `ColorScheme` y añadir una `ThemeExtension<AppTokens>` con: `income`, `expense`, `warning`, `heroGradient`, `cardSurface`, `mutedText`.
  2. Botones, chips, navegación, diálogos: usar el `ColorScheme` (no valores fijos).
  3. Migrar pantalla por pantalla reemplazando `Colors.white` y `Color(0xFF…)` por tokens. Empezar por Resumen, Préstamos, Agenda.
  4. Añadir ajuste "Tema: sistema / claro / oscuro" (persistido) y activar `themeMode`.
- **Aceptación:** en cada pantalla, claro y oscuro sin texto ilegible; buscar `Colors.white` fuera de `theme.dart` devuelve 0 coincidencias en pantallas migradas.

#### T19 🟠 Contraste y tipografía de montos
- **Contraste (calculado a mano sobre fondo blanco; verificar con una herramienta):** ingreso `#1F9D57` ≈ 3,5:1, gasto `#D64545` ≈ 4,4:1, teal `#0E8A86` ≈ 4,2:1. Para **texto pequeño** el mínimo es 4,5:1. Propuesta de colores de **texto** para modo claro: ingreso `#177A44` (≈5,4:1), gasto `#C23B3B` (≈5,3:1), teal `#0A6B68` (ya ≈6,3:1). Los colores originales pueden quedarse para iconos/relleno.
- **Cifras tabulares:** en `MoneyText` y en los totales usar `fontFeatures: [FontFeature.tabularFigures()]` para que las columnas de montos alineen.
- **Signo siempre visible** (ya está en `Money.formatSigned`): mantenerlo.
- **Escalado de fuente:** probar al 130 % (el Manifest ya admite `fontScale`).

#### T19b 🟠 Sistema de movimiento (más animaciones, sin perder velocidad)

Crear `lib/shared/motion.dart`:

```dart
// PROPUESTA sin probar
class AppMotion {
  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);
  static const curve = Curves.easeOutCubic;
  static Duration d(BuildContext c, Duration v) =>
      MediaQuery.of(c).disableAnimations ? Duration.zero : v;
}
```

| Dónde | Animación | Detalle |
|---|---|---|
| Cambio de pestaña (barra inferior) | fundido cruzado 200 ms | `CustomTransitionPage` en las ramas del shell |
| Entrar a un detalle (cuenta, préstamo, inversión) | eje compartido horizontal 280 ms | paquete `animations` (`SharedAxisTransition`) |
| Tarjeta de cuenta → detalle | `Hero` | etiqueta `account-<id>` |
| Botón `+` → formulario de movimiento | contenedor que se expande | `OpenContainer` (paquete `animations`) |
| Totales de Resumen | contador que sube 600 ms | `TweenAnimationBuilder<int>` en `MoneyText` cuando cambia el valor |
| Ocultar/mostrar saldos | `AnimatedSwitcher` 180 ms hacia "••••" | sin desenfoque (barato) |
| Listas al abrir | aparición escalonada 40 ms, **máximo 8 ítems**, 8 px de subida + fundido | solo la primera vez que aparece la pantalla (flag `_seen`), no en cada actualización del stream |
| Cargando | esqueletos con `shimmer` | reemplazan a `CircularProgressIndicator` en listas |
| Pulsar tarjetas/botones | escala 0,97 en 90 ms + `HapticFeedback.selectionClick()` | componente `Pressable` |
| Guardar movimiento | `HapticFeedback.lightImpact()` + check animado | error: `heavyImpact()` |
| Borrar | deslizar + `SnackBar` "Deshacer" | `Dismissible` |
| Gráficos (`fl_chart`) | animación nativa 500 ms | parámetro `duration` |
| Presupuesto superado | pulso suave una vez | no en bucle |

**Reglas de rendimiento para las animaciones:**
- Solo `opacity` y `transform` (nunca animar tamaño de listas ni gradientes grandes).
- `RepaintBoundary` alrededor de elementos que animan dentro de listas.
- Sin `BackdropFilter` (hoy no hay ninguno; que siga así).
- Validar en `flutter run --profile` con la superposición de rendimiento: sin picos sobre el presupuesto de frame.
- Respetar "reducir animaciones" del sistema (`AppMotion.d`).

#### T19c 🟡 Detalles de diseño sugeridos
- **Resumen:** tarjeta principal con patrimonio neto y mini-gráfico de tendencia (7/30 días); debajo, "Ahora": próximo vencimiento de préstamo + próxima alarma.
- **Gasto rápido:** acceso directo del launcher (atajo estático de Android) "Nuevo gasto" que abre el formulario con el teclado numérico ya activo. Es la mejora de velocidad de uso más grande.
- **Estados vacíos:** ya existen ilustraciones para inversiones y reportes; completar con Préstamos, Agenda y Notas.
- **Formularios:** `autofocus` en el monto, atajos de monto (+10, +50, +100), categoría reciente primero.
- **Accesibilidad:** áreas táctiles ≥ 48 dp, `Semantics` en tarjetas de cuenta y montos ("Saldo de Cuenta X: 1.200 bolivianos").

---

### Bloque E — Arquitectura, pruebas y repositorio

#### T20 🔴 Pruebas y CI (hoy: un test de relleno `2 + 2 == 4`)
Escribir, en este orden:

| Prueba | Qué valida |
|---|---|
| `money_test.dart` | parser, formateo, conversión USD↔Bs, redondeo, negativos |
| `loan_logic_test.dart` | interés mensual, pagos parciales, cierre, vencimiento, moneda |
| `balance_test.dart` | con `NativeDatabase.memory()`: saldos con ingresos, gastos, transferencias entre monedas, borrado de transferencia |
| `alarm_ids_test.dart` | sin colisiones (T4) |
| `migration_test.dart` | migrar 1→5, 2→5, 3→5, 4→5 con `SchemaVerifier` de Drift (`drift_dev schema dump`) |
| `backup_roundtrip_test.dart` | exportar con contraseña → restaurar → mismos datos; contraseña incorrecta falla |
| `lockout_test.dart` | 5 fallos bloquean; reloj atrasado no desbloquea (T14) |

CI mínimo `.github/workflows/ci.yml`:

```yaml
name: ci
on: [push, pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { channel: stable, cache: true }
      - run: flutter pub get
      - run: dart run build_runner build --delete-conflicting-outputs
      - run: flutter analyze
      - run: flutter test
```

`analysis_options.yaml` más estricto:

```yaml
include: package:flutter_lints/flutter.yaml
analyzer:
  language:
    strict-casts: true
    strict-inference: true
  errors:
    unawaited_futures: warning
linter:
  rules:
    - avoid_print
    - unawaited_futures
    - prefer_const_constructors
    - prefer_final_locals
    - use_build_context_synchronously
    - cancel_subscriptions
    - close_sinks
```

#### T21 🟠 Organización del código
- `features/finanzas/` tiene **40 archivos planos**. Separar: `cuentas/`, `movimientos/`, `prestamos/`, `inversiones/`, `compras/`, `presupuestos/`, `reportes/`. Cada una con `data/`, `domain/` (funciones puras como `loanTotalOwed`, hoy dentro del repositorio) y pantallas.
- Pantallas muy grandes para dividir en widgets: `resumen_screen` (758 líneas), `bank_card` (642), `dictafono_screen` (~24 KB), `inversion_detail_screen`, `reportes_screen`, `compras_screen`.
- `core/providers.dart` mezcla `databaseProvider` con la máquina de estados de acceso: mover a `core/auth/auth_controller.dart`.
- Los repositorios dependen directamente de `NotificationService` y `AlarmService`: introducir `ReminderScheduler` (T5).
- **Código muerto a eliminar o usar (decidir en T16b):** `PinService`, `PinPad`, `lock_screen.dart`, `setup_pin_screen.dart`.
- Manejo global de errores: `FlutterError.onError` y `PlatformDispatcher.instance.onError` hacia un **log local** (archivo rotativo, sin datos personales). Útil para depurar en el Poco sin internet.
- `README.md` real: qué es, cómo compilar, cómo firmar, cómo restaurar un respaldo, tabla de fases y estado.
- Dependencias: `speech_to_text: 7.4.0` está fijada exacta; las demás con `^`. Unificar criterio y documentar por qué.

---

## 3. Orden de trabajo recomendado

**Etapa 0 — Red de seguridad (antes de tocar nada)**
1. Exportar un respaldo desde la app que usas hoy y copiarlo a la PC.
2. `git tag v1.3.2-estable` y trabajar en ramas.
3. Guardar la llave `.jks` en dos lugares.

**Etapa 1 — Datos y alarmas:** T4 → T1 → T2 → T3 → T6 → T7 → T5 → T7b.
**Etapa 2 — Pruebas de red:** T20 (money, balance, alarm ids, backup roundtrip, migración) — escribirlas *junto* con la etapa 1.
**Etapa 3 — Velocidad:** T9 → T8 → T11 → T10b → T10 → T11b.
**Etapa 4 — Seguridad:** T16b (decisión) → T14 → T15 → T17 → T12 (con respaldo hecho) → T13 (rama aparte).
**Etapa 5 — Diseño:** T18 → T19 → T19b → T19c.
**Etapa 6 — Orden:** T21.

Cada etapa termina con: `flutter analyze`, `flutter test`, prueba en el Poco y un APK nuevo instalado **encima** del anterior para confirmar que los datos sobreviven.

## 4. Prompts listos para pegar en Cursor

> Lee `AGENTS.md` y `REVISION_BITACORA.md`. Haz solo la tarea **T4**. Cambia `alarmId` a `eventId * 100 + occurrence`, mueve los IDs de prueba a valores altos fijos, añade en `AlarmService` un método `cancelLegacyAlarms()` que detenga las alarmas con IDs viejos una sola vez (guarda un flag en SharedPreferences), y escribe `test/alarm_ids_test.dart` con eventos 1..500 y ocurrencias 0..13. No toques nada más. Corre `flutter analyze` y `flutter test` y muéstrame el resultado.

> Lee `AGENTS.md` y `REVISION_BITACORA.md`. Haz solo **T1 y T2**. Reemplaza el respaldo en claro por uno cifrado con contraseña del usuario (SQLCipher `ATTACH … KEY`), copia `user_version` explícitamente, borra el archivo temporal tras compartir, y reemplaza `maxSupportedSchema` por `AppDatabase.currentSchemaVersion`. Añade la UI de contraseña en `respaldo_screen.dart` (mín. 10 caracteres, confirmación, aviso de que no hay recuperación). Escribe `test/backup_roundtrip_test.dart`. Antes de codificar, dime si `sqlcipher_export` conserva `user_version` según tu prueba, no según suposición.

> Lee `AGENTS.md` y `REVISION_BITACORA.md`. Haz solo **T8 y T9** en una rama `perf/db`. Primero crea el sembrador de 20 000 movimientos (solo `kDebugMode`) y mide el tiempo actual de `watchAccountBalances`. Luego añade índices, `foreign_keys = ON` (antes ejecuta `PRAGMA foreign_key_check` y dime qué huérfanos hay), WAL y las consultas SQL agregadas. Sube `schemaVersion` a 5 con migración y test. Muestra antes/después.

> Lee `AGENTS.md` y `REVISION_BITACORA.md`. Haz solo **T18** para las pantallas Resumen, Préstamos y Agenda: completa `ColorScheme` claro/oscuro y `AppTokens`, reemplaza `Colors.white` y `Color(0xFF…)` sueltos por tokens, añade el selector de tema y activa `themeMode`. No cambies lógica. Entrégame capturas descritas de claro y oscuro de cada pantalla y la lista de archivos que aún tienen colores fijos.

## 5. Qué falta por funcionalidad (frente al diseño original)

| Pendiente | Prioridad |
|---|---|
| Editar/borrar movimientos, historial completo y filtros (T6) | Alta |
| Respaldo cifrado (T1) y respaldo automático a una carpeta elegida (SAF) además del manual | Alta |
| Atajo "Nuevo gasto" desde el icono de la app | Media |
| Movimientos recurrentes (sueldo, alquiler, suscripciones) | Media |
| Abrir la pantalla correcta al tocar un aviso (T7b-d) | Media |
| Ajuste de tiempo de bloqueo y tema (T15, T18) | Media |
| Exportar a CSV/PDF para ver en Excel | Baja |
| Widget de pantalla de inicio con saldo oculto por defecto | Baja |
| Búsqueda con FTS5 | Baja |

## 6. Cómo sabremos que quedó bien (criterio final de la versión 1.4)

- Exportar → desinstalar → instalar → restaurar: todo igual, y el archivo exportado no se puede abrir sin contraseña.
- 20 000 movimientos: scroll fluido, Resumen < 300 ms, arranque < 1,5 s.
- Alarma suena bloqueado, tras reiniciar y tras una noche; no hay IDs repetidos; no se piden permisos al guardar.
- Claro y oscuro completos; contraste ≥ 4,5:1 en texto pequeño; fuente al 130 % sin desbordes.
- APK en modo avión con caché limpia se ve y funciona igual (sin permiso de internet si el dictado lo permite).
- `flutter analyze` limpio; pruebas de dinero, saldos, alarmas, migración y respaldo en verde; CI activo.
