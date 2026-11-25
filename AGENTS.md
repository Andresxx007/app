# AGENTS.md — Bitácora (leer completo antes de tocar código)

App Android **personal y 100 % offline** que junta tres módulos: **finanzas** (Bs y USD), **agenda con avisos y alarma despertador** y **notas de voz a texto**. Se instala por APK en el teléfono del dueño (Xiaomi Poco X8 Pro, HyperOS). Sin servidor, sin cuentas en la nube, sin Play Store, costo 0.

El plan de trabajo está en `REVISION_BITACORA.md`, y la hoja de ruta de versiones (1.4 → 2.0) en `docs/BITACORA_SPEC.md`. **Una versión por conversación**, probada en el Poco antes de pasar a la siguiente. Si una tarea de esos archivos contradice este, **este archivo manda**.

## Stack

Flutter + Dart · Riverpod 3 (`Notifier`, `StreamProvider`) · go_router (`StatefulShellRoute.indexedStack`) · Drift sobre SQLite con **SQLCipher** · `flutter_secure_storage` (Keystore) · `local_auth` · `flutter_local_notifications` + `timezone` · `alarm` · `speech_to_text` · `fl_chart` · `flutter_animate`.

## Estructura (feature-first)

```
lib/
  main.dart            arranque
  app/                 app.dart (ciclo de vida, bloqueo), router.dart, theme.dart
  core/
    db/                database.dart (tablas Drift, migraciones), open_encrypted_database.dart
    security/          crypto_kdf, user_auth_service, pin_service, db_key_service, biometric, secure_screen
    backup/            backup_service, recovery_code/recovery_store, backup_policy, auto_backup, backup_folder (SAF, canal Kotlin)
    export/            movements_csv.dart
    notifications/     notification_service (avisos), alarm_service (despertador)
    money/             money.dart (centavos), fx_service.dart (tipo de cambio propio)
    providers.dart     databaseProvider + AuthController (máquina de estados de acceso)
  features/<modulo>/   screens + providers + data/<modulo>_repository.dart
  shared/widgets/      componentes reutilizables
```

Flujo de acceso: `splash → (dbError | needsSetup | locked) → unlocked`. La ruta `/alarma` está exenta del bloqueo a propósito (una alarma debe sonar aunque la app esté bloqueada).

## Reglas que NO se rompen

**Dinero**
1. Todo monto es **entero en centavos** (`int`). Nunca `double` para saldos, montos ni tasas.
2. Todo monto lleva su **moneda** (`BOB` | `USD`). Nunca se suman montos de monedas distintas sin convertir.
3. Tipo de cambio = enteros ×10 000 (`rateE4`), siempre con su `kind` (`official` | `parallel`). El tipo de cambio usado en un movimiento se guarda en el movimiento.
4. Los **saldos se calculan** con SQL (`SUM … GROUP BY`), nunca se guardan ni se calculan trayendo todas las filas a Dart.
5. En pantalla los montos llevan signo `+` o `−` además del color, y cifras tabulares (`FontFeature.tabularFigures()`).

**Fechas**
6. Se guardan en **UTC**, se muestran en hora local. Los rangos de mes se calculan en local y se convierten a UTC para consultar.

**Base de datos**
7. Cualquier cambio de tablas o columnas exige: subir `schemaVersion`, escribir la migración en `onUpgrade`, actualizar `AppDatabase.currentSchemaVersion`, regenerar (`dart run build_runner build --delete-conflicting-outputs`) y añadir/ajustar el test de migración.
8. La clave de SQLCipher vive solo en el Keystore. No loguearla, no exportarla, no moverla.
9. Toda operación que muestra un diálogo del sistema (permisos) o programa alarmas/avisos va **fuera** de `_db.transaction`. La transacción hace solo escrituras SQL.

**Seguridad y privacidad**
10. La app **casi no usa internet**. Única excepción (v1.4): el botón «Consultar BCB» del tipo de cambio, que hace **una** consulta HTTPS a la página pública del BCB cuando el usuario lo pulsa (permiso `INTERNET`, sin enviar datos del usuario). No añadir dependencias que hagan peticiones de red ni analíticas. No cargar fuentes ni imágenes remotas. `INTERNET` es solo para ese botón: nada que maneje datos del usuario usa la red (la captura automática —`lib/core/capture/` y el paquete nativo `capture/`— no puede tener código de red; un test lo vigila).
11. Nada de `print`/`debugPrint` con montos, nombres de personas, notas, usuario, PIN ni contraseña.
12. No mostrar `$e` crudo al usuario (puede revelar rutas). Mensaje amable en pantalla, detalle solo en un log local.
13. Todo respaldo sale **cifrado con el código de recuperación** (24 caracteres, se muestra una vez, guardado en el Keystore) y el temporal se borra al terminar. El CSV de movimientos es la única exportación en claro y la inicia el usuario a mano.
14. No tocar: `applicationId`/`namespace` `bo.jose.bitacora`, la firma (`key.properties`, `*.jks`), ni `android:allowBackup="false"`. Cambiarlos hace perder los datos instalados.

**Alarmas y avisos**
15. Dos niveles: aviso anticipado (`NotificationService`) y alarma de pantalla completa (`AlarmService`). IDs de alarma: `eventId * 100 + ocurrencia`. IDs de aviso: `eventId * 1000 + ocurrencia`. No cambiar sin migrar las alarmas ya programadas.
16. Toda tarea que toque alarmas se prueba en el Poco real: bloqueado, tras reiniciar y tras una noche.

**Interfaz**
17. Colores solo desde `Theme.of(context).colorScheme` o los tokens de `app/theme.dart`. Prohibido `Colors.white` / `Color(0xFF…)` sueltos en pantallas nuevas.
18. Animaciones solo de `opacity` y `transform`, con duraciones de `AppMotion`. Respetar `MediaQuery.disableAnimations`.
19. Listas largas con `ListView.builder`/`SliverList`. Nada de `.map(...).toList()` dentro de un `ListView(children: …)` si la lista puede crecer.
20. Textos de interfaz en español. Los nombres de pantallas existentes (`*_screen.dart`) se mantienen.

## Comandos

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # tras tocar database.dart
flutter analyze
flutter test
flutter run --profile                                      # medir rendimiento en el Poco
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
```

## Definición de "terminado"

- `flutter analyze` sin avisos y `flutter test` en verde.
- Si tocó la base de datos: test de migración + **prueba de ida y vuelta del respaldo** (exportar → borrar datos → restaurar → saldos idénticos).
- Si tocó UI: se ve bien en claro y oscuro, con fuente al 130 % y sin desbordes.
- Si tocó alarmas: probado en el teléfono real (regla 16).
- Un commit por tarea, mensaje en español, imperativo ("Corrige colisión de IDs de alarma").

## Antes de cambiar dependencias o el cifrado

1. Exportar un respaldo desde la app instalada y copiarlo fuera del teléfono.
2. Hacer la tarea en una rama aparte.
3. Probar la actualización **sobre una instalación con datos reales**, no solo instalación limpia.

## Qué NO hacer sin preguntar

Añadir dependencias nuevas · cambiar el motor de estado o de navegación · reescribir pantallas completas "de paso" · subir a `main` algo que no se probó en el teléfono · borrar archivos que no estén listados como código muerto en `REVISION_BITACORA.md`.
