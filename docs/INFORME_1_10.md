# Informe 1.10.0+31 — candidata de uso diario

Rama `feature/1.10` (sale de `release/closing`). Nada se unió a `main`, nada se subió, no hay etiquetas.
Esquema de base de datos: **10, sin cambios**. Sin permisos nuevos y sin dependencias nuevas.
`flutter analyze`: sin avisos · `flutter test`: **608 pruebas en verde** (517 en la 1.9).

Leyenda: ✅ verificado con pruebas ejecutadas en la PC · ⚠️ **no probado en teléfono real** · ❌ no hecho.

## 1. APK y huellas (SHA256)

| APK | Tamaño | SHA256 |
|---|---|---|
| 1.10.0+31 universal | 85,1 MB | `5536281CBE4180EF226322F00C68E68FD8B861380D611CCCD69656AB4A1C7677` |
| 1.10.0+31 arm64-v8a (**el que va al Poco X8 Pro**) | 31,1 MB | `99A65F6B01AC2CFE8B5CEE79B08C9C1594E065C1CD671F3417474890EE4D1ECB` |

Están en `dist/` (fuera de git). Los APK anteriores (1.7, 1.8, 1.9 universal y 1.9 arm64) no se tocaron: sus
huellas siguen siendo las del informe final.

- ✅ Firma idéntica a la de la 1.9 (certificado SHA-256 `6741c005…cc24`, verificado con `apksigner`): se instala
  encima de la 1.9 sin desinstalar.
- ✅ Permisos idénticos a los de la 1.9 (17 entradas, comparadas con `aapt2 dump permissions`). **Sin `CAMERA`.**
  `READ_EXTERNAL_STORAGE` se dejó como estaba (regla B7); `INTERNET` sigue solo para «Consultar BCB».
- ✅ `versionName 1.10.0`, `versionCode 31`.
- ✅ La compilación nativa (Kotlin) terminó bien: incluye los dos métodos nuevos del canal de captura
  (`peekQueue`, `ackQueue`). No hay prueba JVM de ellos y no corrieron en un teléfono.

## 2. Qué se hizo (una fila por paso; un commit por paso)

| Paso | Qué | Estado |
|---|---|---|
| A1 Extractor de pagos | `lib/core/capture/payment_extractor.dart`: monto (Bs/USD, varios formatos), dirección (recibido/enviado), contraparte, ambigüedad → nada. Prueba con **todas** las muestras reales de `test/fixtures/notifications/` | ✅ 7 de 7 (monto y dirección) y 7 de 7 (contraparte) · ⚠️ ver abajo |
| A2 Ingesta | La cola cifrada se lee y se vacía; sin duplicados (mismo minuto); el texto original **no** queda en la base; lo no claro se descarta sin guardar | ✅ 12 pruebas · ⚠️ la parte nativa no corrió en el teléfono |
| A3 Cuenta por app | Cada app marcada pregunta a qué cuenta corresponde; aviso si la moneda no coincide | ✅ |
| A4 «Por confirmar» | Bandeja con Aceptar / Editar / Descartar, tarjeta en «Hoy», aprende comercio → categoría y cuenta | ✅ |
| A5 Interés en la bandeja | Las propuestas de interés mensual salen en la misma bandeja (se calculan al vuelo, no se guardan) | ✅ |
| A6 Pruebas de pantalla | Vacío, aceptar, descartar, editar, sin cuenta, aviso USD/Bs, tarjeta de «Hoy», interés, letra al 160 % | ✅ |
| B1 Primera apertura | Línea en el registro; aviso del tipo de cambio en la primera cuenta en dólares; tarjeta «Registra tu primer gasto…» | ✅ 7 pruebas |
| B2 Movimientos paginados | 100 por página, «Ver más (N)»; filtros y búsqueda en SQL; encabezado con totales de una consulta agregada; CSV con todo lo filtrado | ✅ 6 + 6 pruebas |
| B3 Ganancia por el dólar | «Ganancia por el cambio del dólar (no realizada)» en Patrimonio, con fecha del cambio | ✅ 11 pruebas (3 casos a mano) |
| B4 Contraste | Prueba WCAG de ~35 pares por modo; una corrección; `search_screen` sin colores fijos | ✅ 4 pruebas |
| B5 Foto perdida | Recupera la foto si Android cerró la app con la cámara abierta | ✅ simulado (7) · ⚠️ **no verificable en la PC** |
| B6 Diálogo de eliminar | Prueba del diálogo con préstamos ligados: informa, no borra los préstamos | ✅ 4 pruebas |
| B7 `READ_EXTERNAL_STORAGE` | No se quitó | ✅ (sigue en el APK) |
| C Entrega | Versión, APK x2, informe, pruebas manuales, CHANGELOG y README | ✅ |

### Datos medidos (PC, 20.000 movimientos)

| Consulta de «Movimientos» | Tiempo | Límite |
|---|---|---|
| Primera página (100 filas) | 3 ms | 300 ms |
| Totales del encabezado | 14 ms | 300 ms |
| Filtro por cuenta / por fechas | 2 ms / 2 ms | 300 ms |
| Búsqueda por texto («compra 19») | 22 ms | 1.000 ms |

Antes (1.9) la lista cargaba todo el historial: 384 ms en la PC. En el teléfono los tiempos serán mayores
⚠️ (no medido).

## 3. Lo que NO está probado en un teléfono real (importante)

1. **Captura automática de punta a punta.** El extractor se probó con 7 notificaciones reales (las que mandó el
   dueño) y la ingesta con una cola simulada. Nunca corrió con una notificación recibida de verdad.
2. **Nombres de paquete de las apps** (Yape, BNB, BCP…): se desconocen. Hoy el formato se reconoce por el texto
   del mensaje; si un banco cambia la redacción o manda otro formato, no propondrá nada (y no se rompe nada).
3. **Pagos enviados («pagaste…»)**: no hay ninguna muestra real. Las pruebas usan ejemplos escritos a mano. Si
   la redacción real es distinta, la dirección puede salir mal o no salir (ante duda, no propone).
4. **Código Kotlin nuevo** (`peekQueue`, `ackQueue`): compila en el APK; sin prueba automática; no corrió en el Poco.
5. **Escucha de notificaciones en HyperOS**: que el sistema no mate el servicio con la pantalla apagada ni con
   ahorro de batería no se puede saber desde aquí.
6. **Foto perdida (B5)**: se simuló la respuesta de `retrieveLostData`. Que HyperOS realmente cierre la app con la
   cámara abierta y entregue la foto al volver depende del teléfono y de la versión de `image_picker_android`.
7. **Cámara, galería, Keystore (recibos), menú de compartir, alarmas** — igual que en las versiones anteriores.
8. **Rendimiento en el teléfono**: solo medido en la PC.
9. **Contraste medido con fórmula**, no con los ojos en la pantalla del Poco; los íconos y los colores de marca de
   las tarjetas de banco no se midieron (no son texto).

## 4. Decisiones y límites que conviene saber

- **Interés en la bandeja (A5):** no se guarda en `PendingEntries` (se calcula al vuelo) para no cambiar el esquema.
- **Desactivar la captura** borra la cola, las marcas de apps y las cuentas por app; las propuestas ya extraídas
  (que no contienen el texto original) y los movimientos aceptados no se tocan.
- **Búsqueda en SQL (B2):** reproduce la regla de siempre (nombre, tipo, monto). Una prueba compara 36 búsquedas × 10
  combinaciones de filtros contra la regla anterior y dan lo mismo. Límite: SQLite solo baja a minúsculas las letras
  ASCII; se agregaron las tildes y la «Ñ» del español (y unas pocas del portugués). Otros alfabetos podrían no
  coincidir en mayúsculas/minúsculas.
- **Encabezado de Movimientos (B2):** es nuevo (antes no había totales). Cuenta como ingreso/gasto solo `income` y
  `expense`; transferencias, préstamos e inversiones no suman.
- **Patrimonio (B3):** la tarjeta «Patrimonio neto» solo se ve si hay al menos una inversión (como en la 1.9); sin
  inversiones no se ve la ganancia aunque haya libro de dólares. La frase «Sin esa ganancia, tu patrimonio sería…»
  supone que los dólares del libro son los mismos que tienes en tus cuentas. El formato de monto es el de toda la
  app («+24,00 Bs»), no «+Bs 24».
- **Contraste (B4):** el único par que fallaba era el texto de ayuda de los campos (4,16:1 en claro, 4,41:1 en
  oscuro); ahora usa el color pleno del texto secundario (5,76:1 y 5,46:1). El pie de la tarjeta de patrimonio
  usaba blanco al 55 %; ahora usa el blanco atenuado del tema. Los tokens no cambiaron.
- **Colores de `search_screen`:** eventos → color de aviso del tema; inversiones → color de acento. Los íconos
  distinguen cada tipo.
- **Prueba de rendimiento:** la antigua medición «Movimientos · historial completo» (que fallaba por tiempo
  cuando la PC estaba ocupada compilando) se reemplazó por la primera página, que es lo que la pantalla usa ahora.

## 5. Pendiente

- **Versión 2.0** (según `docs/BITACORA_SPEC.md`): no se empezó.
- **Nuevas muestras de diagnóstico:** el dueño enviará notificaciones de pagos de Bs 1 sin datos personales
  (modo diagnóstico). Se incorporan agregando archivos `.txt` a `test/fixtures/notifications/`; la prueba del
  extractor las recorre sola. Hacen falta sobre todo: un pago **enviado** real y los nombres de paquete.
- **Historial completo todavía en dos lugares:** el filtro de búsqueda y fechas del propio «Resumen» y el detalle
  de una cuenta cargan todos los movimientos correspondientes (no medido en el teléfono). Si se sienten lentos
  con tus datos reales, se paginan igual que «Movimientos».
- **Pruebas en el teléfono:** `docs/PRUEBAS_MANUALES.md`, sección 1.10, en el orden indicado (instalar encima con
  respaldo hecho → activar captura → marcar apps → pago de Bs 1 entre tus cuentas → «Por confirmar»).
## 6. Ajuste 1.10.1+32 (patrimonio)

Pedido por el dueño tras revisar el informe. Único cambio: la ganancia por el cambio del dólar y la frase «Sin esa
ganancia, tu patrimonio sería…» solo se muestran si el libro de dólares (USD + USDT) cubre **justo** el saldo en USD
de las cuentas (no archivadas). Si cubre menos: «Tu libro de dólares cubre 300,00 USD de 500,00 USD». Si el libro
tiene más que las cuentas (o hay libro y ninguna cuenta en dólares): «Tu libro de dólares tiene 300,00 USD y tus
cuentas 100,00 USD». Pruebas: 16 en 	est/fx_unrealized_test.dart (5 nuevas: cobertura exacta, parcial, libro mayor y
las dos de pantalla). 613 pruebas en verde, analyze sin avisos. Esquema, permisos y firma sin cambios.

| APK | Tamaño | SHA256 |
|---|---|---|
| 1.10.1+32 universal | 85,1 MB | `0EF63A2D07AF79BF765D9F670371C1A97E13E02A1CF5C01E8383029F53BB4361` |
| 1.10.1+32 arm64-v8a (**para el Poco**) | 31,1 MB | `FCB9976D8080C5B01FCB5FCC10A4C72E7900D3E6D00EFA3919E17255A931AE1A` |

Verificado: misma firma (`6741c005…cc24`), mismos 17 permisos que la 1.10.0+31, sin `CAMERA`. La 1.10.0+31 queda
en `dist/` sin tocar. **Aviso de instalación:** Flutter suma 2000 al `versionCode` de los APK por arquitectura
(el arm64 de esta versión es 2032), así que una vez instalado el arm64 ya no se puede instalar encima el universal
(sería «bajar de versión»). En el Poco usa siempre el arm64-v8a.
## 7. Ajuste 1.10.2+33 (captura, dictado y acciones rápidas)

Pedido por el dueño tras instalar la 1.10.1: la captura no funcionaba y «Reconectar» no hacía nada.

- **Causa de «Reconectar»:** usaba solo `requestRebind`, que Android documenta para reconectar un servicio que la
  propia app soltó con `requestUnbind`. Cuando lo suelta el sistema (Xiaomi al cerrar la app), no hace nada. Ahora
  apaga y prende el componente del servicio (sin quitar el acceso del usuario) y luego pide la reconexión; la
  pantalla espera hasta 6 s y dice si funcionó. ⚠️ No probado en teléfono.
- **Reconexión sola:** al abrir la app o volver a ella, si hay acceso y el servicio está suelto, se reconecta (máximo
  una vez cada 2 minutos). Las notificaciones que llegaron mientras estaba suelto no se recuperan.
- **Tarjeta «Para que el teléfono no la detenga»:** botones a Inicio automático (pantalla de Xiaomi o ficha de la
  app), Batería (pide «sin restricciones») y, si sigue suelta, Acceso a notificaciones. El código que abre esas
  pantallas vive en `SystemSettings.kt`, fuera de `capture/`, porque el test de red prohíbe `android.net.` ahí.
- **Extractor:** más frases de pago enviado y recibido. Son probables, no muestras reales; los pagos enviados siguen
  pendientes de muestras del modo diagnóstico.
- **Dictado con categoría:** historial del concepto → nombre de categoría en la frase → palabras habituales, solo
  entre las categorías que existen. Selector de categoría en la tarjeta.
- **Acciones rápidas:** Gasto, Ingreso, Transferir, Cuentas, Compras, Invertir, Pasanaku, Recurrentes.

628 pruebas en verde, analyze sin avisos. Sin permisos ni dependencias nuevas, esquema 10.

| APK | Tamaño | SHA256 |
|---|---|---|
| 1.10.2+33 arm64-v8a (**para el Poco**) | 29,4 MB | `5FAB5EC0588837D828302BA1286027DD25408AE67BE3C2CE7F749CECEB59A57C` |

Misma firma (`6741c005…cc24`), `versionCode` 2033 (se instala encima de la 1.10.1 arm64, 2032), mismos 17 permisos.

## 8. Ajuste 1.10.3+34 (búsquedas por páginas, errores y dictado)

- **Resumen y cuenta**: antes, al buscar o filtrar, se cargaba todo el historial
  a memoria y se filtraba en Dart. Ahora `movementPageProvider` pide a la base
  solo la página (`MovementSearch.page`) y los totales; «Ver más» sube el
  límite de 50 en 50 (Resumen) o de 100 en 100 (cuenta). Pruebas en
  `test/resumen_cuenta_paging_test.dart`.
- **Errores (regla 12)**: `lib/shared/friendly_error.dart`. `friendlyError`
  solo deja pasar frases propias en español; todo lo demás (texto de Dart, de
  Drift, rutas) cae en un mensaje genérico. Una prueba recorre `lib/` y falla
  si queda un `$e` crudo (la variable del error) en un texto de pantalla.
- **Dictado**: respaldo para el concepto cuando no hay «en/de/para».
- **Captura**: `ingest()` ya no se detiene si una propuesta falla.
- Esquema 10 sin cambios; sin permisos ni dependencias nuevas; sin red nueva.
- **Sin probar en el teléfono**: todo lo anterior se verificó con pruebas en la
  PC (analyze limpio; 649 pruebas en verde), no en el Poco.
- **APK**: `dist/bitacora-1.10.3+34-arm64-v8a.apk` (29,4 MB), versionCode 2034, 17 permisos (los mismos), misma firma (SHA-256 del certificado 6741c005…cc24). SHA256 del APK: `4A638315949402C6AB3B74CADAF40436A14E93E61E9082E7416CA25FF2A9E2DE`.

## 9. Ajuste 1.10.4+35 (tarjetas de banco en Resumen y Personalizar)

- **Resumen**: `_HeroBalanceCard` acepta `BankTemplate` y pinta con
  `BankCardBgPainter` (el mismo fondo de Cuentas). «Todas tus cuentas» sigue
  con `heroGradient` del tema.
- **Personalizar** (`/cuenta/personalizar`): `AppearanceSelector` +
  `accentProvider` (SharedPreferences) con 6 `AccentPreset`. `buildTheme`
  y `AppTokens` toman el acento.
- Esquema 10 sin cambios; 17 permisos; sin red nueva.
- **APK**: `dist/bitacora-1.10.4+35-arm64-v8a.apk` (29,4 MB), versionCode 2035, 17 permisos (los mismos), misma firma (SHA-256 del certificado 6741c005…cc24). SHA256 del APK: `883C8E40BAADBB9BB5DA11CA445369CA156B2E7A42FAB690B04BE0E0500E9C37`.
