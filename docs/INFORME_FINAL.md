# Informe final — corrida 1.7 + 1.8 + cierre de calidad

Rama: `release/closing` (sale de `feature/1.8`, que sale de `feature/1.7`). Nada se unió a `main`, nada se
subió, no hay etiquetas. Esquema de base de datos: 10. `flutter analyze` sin avisos · `flutter test`:
**517 pruebas en verde** · 7 pruebas JVM (Kotlin) del cifrado de recibos en verde (corrida de la 1.7).

Leyenda: ✅ verificado con pruebas ejecutadas en la PC · ⚠️ **no probado en teléfono real** · ❌ no hecho.

## 1. Qué se construyó

| Versión | APK | Contenido |
|---|---|---|
| 1.4 – 1.6a | (antes de esta corrida) | Confianza (respaldo, recuperación, interés, tipo de cambio), «Hoy», recurrentes, avisos de dinero, dictado, cierre del día, captura automática. Solo se mantuvo: no se tocó su lógica. |
| 1.7.0+28 | `dist/bitacora-1.7.0+28.apk` | Espacios, metas con ritmo y «Apartar», libro de dólares (FIFO), recibos por foto cifrados (`image_picker` + `image`). |
| 1.8.0+29 | `dist/bitacora-1.8.0+29.apk` | Cobrar por WhatsApp (menú de compartir), dividir cuentas, **pasanaku opcional** (5/10/12 u otro número, 2–30). |
| 1.9.0+30 | `dist/bitacora-1.9.0+30.apk` (+ `…-arm64-v8a.apk`) | Cierre de calidad: sin funciones nuevas. |

Informes por versión: `docs/INFORME_1_7.md`, `docs/INFORME_1_8.md`. Detalle de decisiones: `docs/PROGRESO.md`.

## 2. APK y huellas (SHA256)

| APK | Tamaño | SHA256 |
|---|---|---|
| 1.7.0+28 | 84,3 MB | `465193CE8A8B6A177B5A665732702DD2539E92986EE43C21D23F89A54AAE31FD` |
| 1.8.0+29 | 84,9 MB | `69AE948BC137B83D058F241B474C69C05E6224EE87468851DE2E3786F3499385` |
| 1.9.0+30 (universal) | 84,9 MB | `C00A05BA46C266DEFA259DCBAC756C708B4532666CFA34C78B3ABC7025A1C64D` |
| 1.9.0+30 arm64-v8a | 31,1 MB | `9F47DD095B9B78F24D511E1D757B99E6A785306C5A66FD65FC03675A41F19C36` |

Los tres universales llevan la misma firma (SHA256 del certificado `6741c005…cc24`), así que se instalan uno
encima del otro. Permisos de 1.9.0+30 idénticos a los de 1.8.0+29 (comparados con `aapt2 dump badging`).

**Tamaño (C10).** `--split-per-abi`: arm64-v8a 31,1 MB · armeabi-v7a 28,0 MB · x86_64 33,0 MB, contra 84,9 MB del
universal (que lleva las tres arquitecturas). **Recomendación:** instalar en el Poco X8 Pro el
`arm64-v8a` (31,1 MB); dejar el universal solo para un teléfono que no se sepa de qué arquitectura es.
Ambos están firmados con la misma llave; si instalas uno encima del otro funciona porque comparten firma.

## 3. Criterios (resumen; el detalle por criterio está en los informes 1.7 y 1.8)

| Área | Estado |
|---|---|
| Migraciones 8→9 y 9→10 con datos, sin reescribir las anteriores | ✅ `migration_8_to_9_test` (5), `migration_9_to_10_test` (5) |
| Restauración de respaldos de esquemas 5, 6, 7, 8 y 9 hacia el 10 sin perder datos ni saldo, y respaldo nuevo | ✅ `restore_regression_test` (6) + `migration_5_to_6` (4), `6_to_7` (3), `7_to_8` (5) |
| Espacios, metas, libro de dólares (3 casos hechos a mano), recibos (cifrado, borrado con «Deshacer», respaldo) | ✅ en la PC · ⚠️ cámara, galería, Keystore y compartir no probados en teléfono real |
| Cobrar por WhatsApp: texto, que no salga solo | ✅ · ⚠️ menú de compartir en el teléfono |
| Dividir (100/3 = 33,34/33,33/33,33; suma = total para 1–400 centavos entre 1–12 personas) | ✅ · ⚠️ menú de compartir |
| Pasanaku (fechas, cobro 800 con 8 personas turno 3 cuota 100, 5/10/12/2–30, no mueve dinero) | ✅ · ⚠️ avisos del día anterior |
| Sin permisos nuevos; INTERNET solo para «Consultar BCB»; la captura no tiene código de red | ✅ (`capture_no_network_test`, revisión del manifiesto) |
| Rendimiento con 20.000 movimientos (< 1 s) | ✅ ver C4 |
| Letra al 160 %, claro y oscuro en las pantallas nuevas | ✅ pruebas de pantalla · ⚠️ no revisado a ojo en el Poco |
| Todo lo que corre en el teléfono (cámara, Keystore, notificaciones, alarmas de HyperOS, captura) | ⚠️ **no probado en teléfono real** |

## 4. Cierre de calidad (C1–C11)

Regla seguida: no se agregó ninguna función; lo claramente defectuoso se corrigió, lo demás queda como decisión tuya.

**C1 Permisos y red — revisado.** Manifiesto: `USE_BIOMETRIC`, `USE_FINGERPRINT`, `POST_NOTIFICATIONS`, `VIBRATE`,
`RECEIVE_BOOT_COMPLETED`, `SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`, `WAKE_LOCK`, `USE_FULL_SCREEN_INTENT`,
`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `ACCESS_NOTIFICATION_POLICY`,
`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, `RECORD_AUDIO`, `INTERNET`, `READ_EXTERNAL_STORAGE`. Sin `CAMERA`, sin
`QUERY_ALL_PACKAGES`. El único código de red es `lib/core/money/bcb_rate.dart` (botón «Consultar BCB»).
`usesCleartextTraffic=false`, `allowBackup=false`, sin SDK de análisis. *Decisión tuya:* `READ_EXTERNAL_STORAGE`
parece heredado y podría sobrar; no lo toqué porque quitarlo no se puede probar sin el teléfono.

**C2 Privacidad — revisado y corregido.** La cola de captura no guarda el texto de la notificación (solo paquete,
nombre de la app, horas y un hash para no repetir). Kotlin no escribe registros. *Corregido:* todos los
`debugPrint` de Dart ahora van detrás de `kDebugMode`, así la versión release no escribe mensajes
(`main.dart`, `startup_permissions.dart`, `secure_screen.dart`). Los recibos van cifrados en el teléfono.

**C3 Migración y respaldo — ✅.** Matriz 5→10, 6→10, 7→10, 8→10, 9→10 y «respaldo nuevo → instalación limpia»: todas
en verde (cuentas, categorías, movimientos y préstamos con el mismo conteo y el mismo saldo).

**C4 Rendimiento con 20.000 movimientos — corregido.** Medido en la PC con `test/performance_test.dart`
(2 cuentas, 12 categorías, ~2,3 años de movimientos, 60 lotes de dólares):

| Consulta | Tiempo |
|---|---|
| Resumen · saldos por cuenta | 30 ms |
| Resumen · resumen del mes | 14 ms |
| Resumen · últimos 20 | 23 ms |
| Hoy · cargar | 67 ms |
| Reportes · gasto por categoría / últimos 6 meses / inversiones | 2 / 7 / 4 ms |
| Dólares · lotes | 7 ms |
| Editar un movimiento (uno por id) | 3 ms |
| Movimientos · historial completo | 384 ms |

Defecto encontrado: el *resumen del mes* observaba el historial completo solo para enterarse de cambios, y abrir un
movimiento para editarlo lo cargaba entero (≈ 280–380 ms en la PC por apertura, bastante más en el teléfono).
*Corregido:* un disparador que no lee filas (`transactionsTickProvider`) y `transactionById`. Antes/después:
cargar las 20.000 filas ≈ 280–380 ms → 3 ms por consulta de un movimiento; el resumen del mes dejó de leerlas.
Todo lo que el Resumen pide queda por debajo de 100 ms. *Queda:* la lista «Movimientos» sigue leyendo todo el
historial (384 ms en la PC; en el Poco puede acercarse a 1 s). Paginarla sería una función nueva: **decisión tuya**.

**C5 Interfaz — revisado y corregido.** Corregido: `categorias_screen` usaba colores fijos (`AppColors.navy`,
`Colors.white`…) que se leían mal en oscuro → ahora usa el tema. *Colores fijos que quedan (intencionales o
decisión tuya):* `bank_card`, `brand_mark`, splash, `alarma_ring` y los degradados de «hero» (identidad de marca),
colores de tipo en `search_screen` (líneas 164–167) y acentos `AppColors.teal`/`royal`. Las pantallas nuevas
tienen prueba al 160 % y en oscuro; **no medí el contraste 4,5:1 pantalla por pantalla** (se confía en los
tokens) ni lo vi en el Poco.

**C6 Acciones destructivas — revisado y corregido.** Confirmaciones existentes: eliminar cuenta, lote de dólares,
restaurar, apagar la captura, movimiento, pasanaku y recurrente. *Corregido:* eliminar un espacio no pedía
confirmación → ahora la pide (prueba nueva). No hay pantalla para borrar metas, así que no hay camino destructivo.
Archivar un espacio es reversible.

**C7 Primera apertura — revisado (no corregido: son textos y decisiones tuyas).**
Flujo: `/setup` (usuario + contraseña, «Mín. 8 caracteres, letra y número») → `/codigo` (código de recuperación) →
`/resumen`.
- ✅ El código es obligatorio: el router lleva a `/codigo` hasta que se confirma con los últimos 4 caracteres.
- ✅ Resumen vacío dice «Aún no tienes cuentas» y tiene el botón «Agregar cuenta».
- Dónde se puede perder un usuario nuevo: (1) la pantalla de registro solo dice «Tus finanzas y notas quedan cifradas
  en este teléfono»; **no explica en una frase qué hace la app**. (2) **No se pide un tipo de cambio inicial**: se pide
  solo cuando hay saldo en dólares (correcto para quien usa solo Bs, pero quien abre una cuenta en USD lo descubre
  tarde). (3) Después de crear la cuenta no hay una guía hacia el primer movimiento (solo el botón «Movimiento»).
  Ninguno bloquea el uso. ⚠️ No lo recorrí en un teléfono.

**C8 Firma — revisado.** `android/app/build.gradle.kts` exige firma real y falla si falta `key.properties` (no firma
con la llave de debug). Llave: `bitacora/android/upload-keystore.jks`; datos en `bitacora/android/key.properties`
(campos `storePassword`, `keyPassword`, `keyAlias`, `storeFile`; no imprimí ningún valor). Ambos están en
`.gitignore` y fuera de git. Certificado: `CN=Bitacora Test` (llave de desarrollo), el mismo en todos los APK
desde la 1.5.x. **Si se pierde** la llave o las contraseñas: no se puede publicar una versión que Android acepte
como actualización de la instalada; habría que desinstalar (se pierden los datos sin respaldo) e instalar una con
llave nueva. **Cómo guardarla:** copia `upload-keystore.jks` y `key.properties` a un pendrive o a un gestor de
contraseñas, fuera de la computadora, y guarda las contraseñas aparte.

**C9 Documentación.** `README.md` actualizado, `CHANGELOG.md` nuevo (1.4 → 1.9), `docs/PRUEBAS_MANUALES.md` con una
sección y un formato de resultados por versión (1.4 a 1.9).

**C10 Tamaño:** ver sección 2. **C11 APK 1.9.0+30:** ver sección 2.

## 5. Pendiente (no construido)

- **1.6b** (bandeja «Por confirmar» de la captura automática) y **2.0**: quedan fuera por orden del prompt maestro.
- El pasanaku **sí** se construyó (tu mensaje lo pidió); no queda pendiente.

## 6. Riesgos conocidos y desviaciones

Desviaciones respecto al spec o al prompt:
1. **Ventana de ritmo de metas inclusiva** (`!isBefore`); el seudocódigo del spec usa `isAfter` y dejaría fuera el primer aporte.
2. **Recibos descifrados dentro del respaldo** (que ya va cifrado con tu código) y recifrados al restaurar.
3. **La regla «separar lo ahorrado de lo que cambió el dólar» no se construyó en Reportes**; solo está en la pantalla Dólares y en la frase de «Hoy».
4. **Fecha del mensaje de cobro** = fecha en que se prestó el dinero.
5. **Dividir guarda como gasto solo mi parte**; los demás quedan como préstamos prestados ligados.
6. **Pasanaku** construido aunque el prompt decía que no (ver Interpretación abajo).

Riesgos para el Poco:
- Xiaomi/HyperOS puede matar el servicio de captura o las alarmas; hay «Salud de alarmas», pero no se probó.
- AES-GCM con Keystore, cámara, galería y menú de compartir solo corren en el teléfono. HyperOS puede cerrar la app al abrir la cámara (sin `retrieveLostData`).
- Los préstamos no tienen espacio: sus movimientos nacen en «Personal».
- Eliminar un gasto con préstamos ligados: el diálogo no tiene prueba automática.
- No se valida saldo al anotar la cuota del pasanaku como gasto.
- La lista «Movimientos» carga todo el historial (ver C4).

## 7. Decisiones que se tomaron por ti

- **Fotos:** el paquete `image` (junto con `image_picker`) recorta a 1280 px y comprime a JPEG 70. Son las dos únicas
  dependencias nuevas de toda la corrida.
- **Pasanaku:** interpreté «que sea opcional» como: no aparece nada hasta crearlo (solo la fila «Pasanaku» en
  Mi cuenta); atajos 5/10/12 y «Otro número» (2–30); no mueve dinero y lo dice en pantalla.

## 8. Commits por rama

- `feature/1.7`: `f403d5c` esquema 9 · `09abc72` espacios · `76c299a` metas · `cee4011` libro de dólares ·
  `d4de612` recibos · `eb46c96` cierre 1.7.0+28 (sobre las ramas `feature/1.5b` y `feature/1.6`, que contienen 1.5.3 y 1.6.0).
- `feature/1.8`: `5ac50e6` esquema 10 · `dc714f3` cobrar por WhatsApp · `6007617` dividir · `2718657` pasanaku · `10d1cb2` cierre 1.8.0+29.
- `release/closing`: `083b174` C2/C5/C6 · `9894bf0` C4 · más los commits de documentación y versión 1.9.0+30 de este paso.

## 9. Qué probar en el Poco, en este orden

1. **Instalar encima** la 1.9 (`arm64-v8a`) sobre la 1.8 con un respaldo hecho antes y copiado fuera del teléfono. Que los datos sigan.
2. **Restauración en teléfono limpio** (archivo + código), con «Incluir recibos» encendido.
3. **Recibos:** cámara (sin permiso), galería, abrir, compartir, eliminar con «Deshacer». Tiempo de guardar una foto.
4. **Avisos de noche** con la pantalla bloqueada: alarma importante, aviso de dinero cerca de las 9:00, máximo 3 al día.
5. **Menú de compartir:** cobrar por WhatsApp y el detalle de dividir; que el texto llegue completo.
6. **Pasanaku:** crear uno de 8, turno 3; pagar, cobrar, deshacer; aviso del día anterior.
7. **Dólares:** dos lotes, una venta, comparar la ganancia con tu cuenta hecha a mano.
8. **Captura automática** unos días con tus bancos (¿Xiaomi la mata?).
9. **Letra al 130 % y 160 %, claro y oscuro**, recorriendo Espacios, Metas, Dólares, Dividir y Pasanaku.
10. **Rendimiento real:** abrir Resumen, Hoy, Reportes, Dólares y «Movimientos» con tus datos.

Formato para pasar resultados: al final de cada sección de `docs/PRUEBAS_MANUALES.md`.
