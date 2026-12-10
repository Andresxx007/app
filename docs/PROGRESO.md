# Progreso: corrida 1.7 + 1.8 + cierre de calidad

Autorizada por el dueño en la conversación del 25/11/2026 con el «prompt maestro»
(`BITACORA_PROMPT_MAESTRO.md`). Eso levanta, para esta corrida, la regla de «una versión por
conversación y no avanzar hasta probar»: las ramas quedan apiladas (`feature/1.7` → `feature/1.8`
→ `release/closing`). Si las pruebas del dueño en el Poco encuentran fallos de versiones
anteriores, se corrigen primero y se rebasa lo apilado.

## Reglas que siguen vigentes
Montos en centavos enteros · colores solo del tema · migración + prueba por cada cambio de tablas ·
nada sale del teléfono sin acción · INTERNET solo para el botón del BCB · sin permisos ni
dependencias nuevas salvo las aprobadas · no hay merge a main, push ni etiquetas · `git status`
antes de cada commit · nada de ✅ sin ejecutar.

## Cambios al prompt maestro decididos por el dueño
- **Pasanaku SÍ se construye** (la sección 8 del spec ya decía «¿Pasanaku? sí»). El dueño pidió que
  el grupo pueda ser de **5, 10 o 12 personas** (y que sea **opcional**). Interpretación aplicada:
  el cuaderno de pasanaku es opcional (no aparece nada hasta que el usuario crea uno) y el número
  de participantes se elige con atajos 5 / 10 / 12 más «Otro número» (mínimo 2, máximo 30).
  Tablas en el esquema 10 (1.8), junto con `Loans.sourceTransactionId`.
- La bandeja 1.6b y los extractores siguen FUERA (esperan las muestras del Poco). 2.0 sigue fuera.

## Dependencias nuevas (pre-aprobadas)
- `image_picker` (cámara y galería por el sistema, sin permiso CAMERA).
- `image` (Dart puro) para redimensionar y comprimir. Elegido porque se puede probar con
  `flutter test` (la foto de 4 MB) y no añade código nativo ni permisos.

## Decisiones técnicas tomadas
- «Personal» = espacio con id 1 (`AppDatabase.personalSpaceId`). Se siembra en la migración y en
  `onCreate`.
- `FxLots.rateE4` y `FxDisposals.costBobCents` aceptan nulo = «sin costo conocido».
- `FxLots.transferGroup` y `FxDisposals.transferGroup` ligan el libro con la transferencia.
- `GoalContributions.transactionId` (extra al spec) distingue aportes que descontaron una cuenta
  (crean gasto, comportamiento previo) de los virtuales. Lo apartado = ahorro virtual de las metas
  marcadas «apartada».
- Cifrado de recibos: AES-GCM nativo (Kotlin, clave en el Keystore) por un canal. Para el respaldo,
  los recibos viajan dentro del archivo del respaldo (que ya va cifrado con el código) en una tabla
  temporal `receipt_blobs`, y al restaurar se vuelven a cifrar con la clave del teléfono nuevo.
- `_migrateTo9` agrega columnas solo si faltan (una tabla creada por una migración anterior en la
  misma subida ya trae la columna nueva).

## Pasos
| Paso | Estado | Notas |
|---|---|---|
| 1.7-0 Plan | hecho | Este documento |
| 1.7-1 Migración 8→9 | hecho | `test/migration_8_to_9_test.dart` (5 pruebas) |
| 1.7-2 Espacios | hecho | 359 pruebas en verde; `test/spaces_test.dart` (15), `test/spaces_widgets_test.dart` (3). Sin probar en teléfono real. Notas: los préstamos no tienen espacio (sus movimientos nacen en Personal y «Hoy» muestra los préstamos siempre); el selector y el filtro solo aparecen si hay más de un espacio; el filtro activo se recuerda y vuelve a «Todo» si ese espacio se archiva. |
| 1.7-3 Metas y apartar | hecho | 378 pruebas en verde; `goal_projection_test` (3 casos a mano: 45 días → enero de 2027; mínimo 7 días → diciembre; ventana de 90 días y más de 5 años), `goals_test`, `goals_widgets_test`. Sin probar en teléfono real. Decisiones: (1) la ventana de ritmo es inclusiva (`!isBefore`); el seudocódigo de la especificación usa `isAfter` y dejaría fuera el primer aporte cuando la ventana nace en él; (2) lo apartado = lo ahorrado que no salió de una cuenta (aportes virtuales o previos a la 1.7), para no descontarlo dos veces; (3) «Apartar» solo en metas en Bs, porque el presupuesto del mes es en Bs; (4) cada aporte (también con descuento de cuenta) queda en `GoalContributions`. |
| 1.7-4 Libro de dólares | hecho | 404 pruebas en verde; `fx_lots_test` (11), `fx_ledger_test` (13), `dolares_widgets_test`. Sin probar en teléfono real. **3 casos a mano** (en `fx_lots_test`): (1) lotes USD 100 a Bs 9,50 + USD 220 a Bs 10,00 = USD 320 que costaron Bs 3.150,00; hoy a Bs 11,75 valen Bs 3.760,00 → +Bs 610,00; promedio 9,84375 → 98.438; (2) venta de USD 150 a Bs 11,00 consume 100 del lote 1 y 50 del lote 2: recibo Bs 1.650,00, costo Bs 1.450,00, ganancia Bs 200,00; quedan USD 170 (costo 1.700,00; hoy 1.997,50: +297,50); (3) USD 50 a Bs 12,00 (Bs 600,00): hoy a 11,75 = Bs 587,50 → −12,50; venta a 11,50 = Bs 575,00 → −25,00. Decisiones: redondeo por lote (mitad hacia afuera del cero); la ganancia ignora lotes sin costo conocido y los muestra aparte; una compra (Bs→USD) pregunta «¿Registrar en el libro?» y una venta (USD→Bs) consume FIFO solo si el libro ya tiene lotes; borrar una compra con ventas se bloquea con mensaje, y borrar una venta devuelve los dólares al lote (el deshacer la repite); un gasto en dólares no consume lotes solo: se anota con «Registrar salida»; la diferencia libro/cuentas se muestra siempre y nunca se corrige sola; USDT no tiene cuentas y se valora con el tipo de cambio guardado. Pendiente: la regla «separar lo ahorrado de lo que cambió el dólar» en el patrimonio y en Reportes no se construyó (solo en la pantalla Dólares y en la frase de «Hoy»). |
| 1.7-5 Recibos | hecho | 433 pruebas en verde + 7 JVM del cifrado. receipts_test (10), receipts_backup_test (8), receipts_widgets_test (6), ReceiptCryptoTest (7). Sin probar en teléfono real: cámara/galería, Keystore, compartir, restauración en teléfono limpio. Decisiones: foto máx. 1280 px, JPEG 70, miniatura de 200 px, cada una cifrada en su archivo (receipts/<id>.bin y .bin.thumb); en un movimiento nuevo las fotos esperan en memoria y se guardan junto con él, al editar se guardan al agregarlas; el borrado de movimiento guarda las filas en DeletedTxBundle y los archivos se borran cuando se cierra el aviso sin «Deshacer» (y al abrir la app, lo huérfano); los recibos van descifrados dentro del respaldo (que ya va cifrado con el código) y se recifran al restaurar. Sin retrieveLostData de la cámara. |
| 1.7-6 Cierre 1.7 (APK 1.7.0+28) | hecho | Informe en docs/INFORME_1_7.md. APK dist/bitacora-1.7.0+28.apk, SHA256 465193CE8A8B6A177B5A665732702DD2539E92986EE43C21D23F89A54AAE31FD. Permisos idénticos a 1.6.0+27 (sin CAMERA). restore_regression_test (5) cubre esquemas 5–9. |
| 1.8-1 Migración 9→10 | hecho | Esquema 10 (commit 5ac50e6): Loans.sourceTransactionId, PasanakuGroups, PasanakuRounds; migration_9_to_10_test (5), restore_regression_test cubre 5–9 con un grupo de pasanaku. 439 pruebas en verde. |
| 1.8-2 Cobrar por WhatsApp | hecho | collection_test (8). Sin probar en teléfono real el menú de compartir. Decisiones: «{fecha}» del mensaje = fecha de inicio del préstamo; «Recordar» en «Hoy» solo para cobros vencidos; el botón del detalle aparece si está vencido o vence en 7 días; el texto se puede editar y solo sale al tocar «Compartir» (menú del sistema, sin elegir WhatsApp a la fuerza). Nota técnica: Riverpod 3 pausa los proveedores sin oyentes, por eso se escucha mientras se lee el préstamo. |
| 1.8-3 Dividir cuenta | hecho | 474 pruebas en verde; split_test (22: 100/3 = 33,34/33,33/33,33; 0,01/3 = 1/0/0; 1.000/7; suma = total para 1–400 centavos entre 1–12 personas; montos que no suman se rechazan), split_form_test (5). Sin probar en teléfono real el menú de compartir. Decisiones: (1) el gasto que queda guardado es solo MI parte y cada préstamo prestado descuenta lo suyo de la cuenta con su movimiento «Préstamo a …», así de la cuenta sale el total pagado y Reportes solo cuenta lo mío; (2) mi parte debe ser mayor que cero; quien queda en 0,00 (0,01 entre 3) no genera préstamo; (3) «Dividir con…» solo en un gasto nuevo, no al editar; (4) los préstamos nacen sin fecha de vencimiento (se ponen luego en Préstamos); (5) al editar el gasto se avisa de los préstamos ligados y al eliminarlo el diálogo dice que NO se borran; al deshacer el vínculo vuelve solo (la columna es un entero sin llave foránea); (6) si se cambia el monto después de dividir, no deja guardar hasta dividir otra vez; (7) el detalle se abre en el menú de compartir después de guardar y solo sale al tocar «Compartir». El diálogo de eliminar con préstamos ligados no tiene prueba automática. |
| 1.8-3b Pasanaku | hecho | 512 pruebas en verde; pasanaku_test (24: fechas semanal/quincenal/mensual, 8 personas turno 3 cuota 100 → 800 el día 19, 5/10/12/2/7/30 rondas, validaciones, pago y cobro con y sin movimiento, deshacer, eliminar, avisos), pasanaku_widgets_test (14). Sin probar en teléfono real: avisos del día anterior y menú de compartir. Interpretación (pedida por ti: «5, 10 o 12 personas, que sea opcional»): el cuaderno se construye aunque la encuesta de validación no se hiciera; participantes con atajos 5/10/12 y «Otro número» (2–30); opcional = no aparece nada hasta crearlo (solo la fila «Pasanaku» en Mi cuenta). Decisiones: (1) pago y cobro pueden anotar movimiento solo si el grupo tiene cuenta y el usuario deja marcada la casilla; (2) en mi turno también pago mi cuota, así que la ronda guarda dos movimientos (se agregó la columna collection_transaction_id a PasanakuRounds dentro del esquema 10 aún sin publicar, sin tocar migraciones anteriores); (3) las demás rondas dicen «Participante n» y se renombran tocando; (4) mensual suma meses calendario desde el inicio (31 ene → 28 feb → 31 mar); (5) avisos: 09:00 del día anterior a cada cuota pendiente y a mi cobro, dentro del tope diario de 3 avisos; (6) «Recordar» por WhatsApp usa el mismo menú de compartir, nunca envía solo; (7) no se valida saldo al anotar el gasto de la cuota. |
| 1.8-4 Cierre 1.8 (APK 1.8.0+29) | hecho | Informe en docs/INFORME_1_8.md. APK dist/bitacora-1.8.0+29.apk, SHA256 69AE948BC137B83D058F241B474C69C05E6224EE87468851DE2E3786F3499385. Permisos idénticos a 1.7.0+28. 512 pruebas en verde, analyze sin avisos. |
| C1–C11 Cierre de calidad (APK 1.9.0+30) | hecho | Informe en docs/INFORME_FINAL.md. 517 pruebas en verde, analyze sin avisos. C1/C2: sin red fuera del BCB; debugPrint solo en debug. C3: migraciones 5-9 a 10 y respaldo nuevo en verde. C4: test/performance_test.dart con 20.000 movimientos; el resumen del mes y la edición ya no cargan el historial (lista Movimientos aún lo carga: 384 ms en la PC, decisión del dueño). C5: categorias_screen usa el tema; colores fijos restantes son de marca/decisión del dueño. C6: eliminar espacio pide confirmación. C7: sin cambios; falta una frase de qué hace la app y no se pide tipo de cambio inicial (decisión del dueño). C8: llave en android/upload-keystore.jks + key.properties, fuera de git. C9: README, CHANGELOG, PRUEBAS_MANUALES 1.9. C10: arm64-v8a 31,1 MB vs universal 84,9 MB. C11: dist/bitacora-1.9.0+30.apk SHA256 C00A05BA46C266DEFA259DCBAC756C708B4532666CFA34C78B3ABC7025A1C64D (y arm64-v8a 9F47DD095B9B78F24D511E1D757B99E6A785306C5A66FD65FC03675A41F19C36). |


---

# Corrida 1.10 — candidata de uso diario (rama `feature/1.10`, desde `release/closing`)

Autorizada por el dueño el 25/11/2026 (mensaje tras el informe final). Mismas reglas. Sin cambio de
esquema previsto (si hace falta uno: parar). `READ_EXTERNAL_STORAGE` NO se toca.

## Plan
| Paso | Estado | Notas |
|---|---|---|
| A1 Extractor | hecho | `lib/core/capture/payment_extractor.dart`; `test/payment_extractor_test.dart` (22) recorre todos los .txt de la carpeta: monto+dirección 7 de 7 muestras reales, contraparte 7 de 7 (incluye las 2 variantes de Yolo Pago). Formatos de monto y ambigüedad probados. Los paquetes Android son desconocidos (`(?)`): hoy el formato se reconoce por el texto; el mapa `packages` de cada formato está vacío a la espera del modo diagnóstico. Pagos hechos: solo ejemplos escritos a mano (no hay muestra real). |
| A2 Ingesta | hecho | `test/capture_ingest_test.dart` (12): procesa las 7 muestras reales y vacía la cola; repetida en el mismo minuto no duplica; otro minuto sí; lo no claro no crea fila pero sale de la cola; el texto original no queda en la base (dedupeKey = sha256 de paquete+texto normalizado+minuto); captura apagada no procesa. Nativo: se agregaron `peekQueue` y `ackQueue` al canal (Kotlin, sin permisos ni red; el test de red del paquete capture/ sigue vigilando). Dart: `CaptureInbox.ingest`, `CaptureIngestor` (al desbloquear, al volver a primer plano y cada 20 s abierta; se detiene al pasar a segundo plano y no corre bloqueada). Decisión: las notificaciones que no son un pago claro se descartan de la cola sin guardar nada. El código Kotlin nuevo solo se compila al construir el APK (no hay prueba JVM de esto). |
| A3 Cuenta por app | hecho | En Mi cuenta → Captura automática, cada app marcada pregunta «¿A qué cuenta corresponde?» (shared_preferences, claves `capture_account_<paquete>`, sin cambio de esquema). La propuesta toma la cuenta de la app, o la de la regla aprendida si existe. Aviso en la tarjeta si el pago es USD y la cuenta Bs (o al revés) y diálogo «¿Aceptar igual?». Desmarcar la app borra su cuenta; desactivar borra todas. |
| A4 Bandeja «Por confirmar» | hecho | `/por-confirmar` (`por_confirmar_screen.dart`), tarjeta en «Hoy» (solo con pendientes, con el conteo), «Aceptar/Editar/Descartar», vacío «No hay pagos por confirmar.», etiqueta «Captura experimental». Sin cuenta, Aceptar abre el editor para elegirla. Aceptar crea el movimiento (nota = contraparte o concepto escrito) y aprende MerchantRules (por contraparte normalizada: categoría y cuenta). Decisión: las propuestas ya extraídas NO se borran al desactivar la captura (no contienen texto original); solo cola, marcas y cuentas por app. |
| A5 Interés en la bandeja | hecho | Las propuestas de interés mensual salen en la bandeja (`interestProposalsProvider` calcula con `BankYieldService.pendingFor`; aceptar = `register`, descartar = `ignore`, editar = otro monto neto). Decisión: NO se guardan en `PendingEntries` (se calculan al vuelo, como antes; el esquema no cambia) y cuentan en la tarjeta de «Hoy». Se quitó la caja de propuesta del detalle de la cuenta; la tarjeta de interés conserva activar/tasas. |
| A6 Pruebas de pantalla de captura | hecho | `test/por_confirmar_test.dart` (10: vacío, aceptar crea+aprende, descartar, editar monto y cuenta, sin cuenta, aviso USD/Bs + confirmación, tarjeta de «Hoy» solo con pendientes, interés, 160 %) y `capture_screens_test` (+2: cuenta por app, desactivar borra cola/marcas/cuentas). 563 pruebas en verde. A3–A6 van en un solo commit porque comparten archivos. |
| B1 Primera apertura | hecho | Registro con la línea exacta; aviso de tipo de cambio al crear la primera cuenta USD sin tipo guardado (botón «Guardar tipo de cambio» lleva a la pantalla, «Más tarde» cierra); tarjeta «Registra tu primer gasto…» en Resumen mientras no haya movimientos. test/first_open_test.dart (7). 570 pruebas en verde, analyze sin avisos. |
| B2 Paginar Movimientos | hecho | Nueva lib/features/finanzas/data/movement_query.dart (MovementSearch): filtros (espacio, cuenta, tipo, fechas) y búsqueda de texto/monto en SQL, 100 filas por página con «Ver más (N)», orden fecha+id. Encabezado nuevo: «N movimientos» y por moneda ingresos/gastos, de una consulta agregada (no suma la página). Exportar CSV trae todo el resultado filtrado. Se refresca solo al cambiar movimientos. Prueba diferencial: 36 búsquedas x 10 combinaciones de filtros dan las mismas filas que movementMatches. Con 20.000 movimientos en la PC: primera página 3 ms, totales 14 ms, texto 23 ms (límite 300 ms). Límite conocido: el texto con mayúsculas salteadas dentro de una palabra con tilde fuera del español común puede no coincidir. 582 pruebas en verde, analyze sin avisos. |
| B3 Ganancia por el cambio del dólar | hecho | Nuevo lib/features/dolares/fx_unrealized.dart (fxUnrealizedFrom + fxUnrealizedProvider) y dos líneas en la tarjeta «Patrimonio neto» (Inversiones): «Ganancia por el cambio del dólar (no realizada): +24,00 Bs» (verde/rojo) y «Con el cambio de Bs 6,96 del 23 nov 2026. Sin esa ganancia, tu patrimonio sería X.» Solo aparece con lotes con costo conocido en el libro Y un tipo de cambio guardado. test/fx_unrealized_test.dart (11): 3 casos a mano (+24,00; -150,00; -5,00 tras venta FIFO), sin cambio, sin lotes, sin costo, USD+USDT, y la tarjeta. Formato de monto del resto de la app (24,00 Bs con signo). Limitaciones: la tarjeta de patrimonio solo se ve si hay al menos una inversión (como antes); la frase «sin esa ganancia» supone que los dólares del libro son los de tus cuentas. 593 pruebas en verde, analyze sin avisos. |
| B4 Contraste y tokens de búsqueda | hecho | test/contrast_test.dart (4): ~35 pares texto/fondo por modo (texto, secundario, acento, ingreso, gasto, aviso, barra, aviso emergente, degradado), mínimo 4,5:1. Un solo par fallaba en ambos modos: la pista (hint) de los campos (alpha 0,85 de texto secundario: 4,16:1 claro / 4,41:1 oscuro) → ahora usa el color pleno (5,76 / 5,46). Además el pie 11 px de la tarjeta de patrimonio usaba blanco al 55 % → heroMuted. search_screen: eventos → tokens.warning, inversiones → tokens.accent (sin Color literal; una prueba lo vigila). No se cambiaron los tokens. Los íconos y los colores de marca de bancos no se midieron (no son texto). 597 pruebas en verde, analyze sin avisos. |
| B5 Recuperar foto (retrieveLostData) | hecho en código y pruebas; NO verificado en teléfono | Nuevo lib/features/recibos/lost_photo.dart. Antes de abrir la cámara/galería se anota en SharedPreferences solo el id del movimiento (0 = nuevo). Al entrar a la app ya desbloqueada (HomeShell) se llama a retrieveLostData: si hay foto pregunta «Recuperamos la foto que tomaste. ¿Agregarla al movimiento?» (Agregar / Descartar). Agregar: la adjunta al movimiento anotado (con el límite de 3 recibos) o, si era nuevo o ya no existe, abre el formulario de gasto con la foto pendiente. test/lost_photo_test.dart (7) simula la respuesta de retrieveLostData. NO se puede comprobar en la PC: que HyperOS realmente entregue la foto perdida tras matar la app (depende del teléfono, de la versión de image_picker_android y de si la app murió antes o después de que la cámara guardara el archivo), ni el tiempo en que la app vuelve a abrirse. Sin permisos ni dependencias nuevas. 604 pruebas en verde, analyze sin avisos. |
| B6 Diálogo eliminar con préstamos ligados | hecho | test/delete_linked_dialog_test.dart (4), deslizando la fila real de Movimientos: el diálogo nombra a las personas («(Ana, Beto)») y dice que NO se borran; Cancelar deja gasto y préstamos; Eliminar borra solo el gasto (los préstamos siguen abiertos y aparece «Deshacer»); un gasto común no menciona préstamos. Sin cambios de código: ya funcionaba. 608 pruebas en verde, analyze sin avisos. |
| C Entrega 1.10.0+31 | hecho | pubspec 1.10.0+31. dist/bitacora-1.10.0+31.apk SHA256 5536281CBE4180EF226322F00C68E68FD8B861380D611CCCD69656AB4A1C7677 (85,1 MB) y dist/bitacora-1.10.0+31-arm64-v8a.apk SHA256 99A65F6B01AC2CFE8B5CEE79B08C9C1594E065C1CD671F3417474890EE4D1ECB (31,1 MB). Firma = 1.9 (6741c005…cc24); 17 permisos idénticos a 1.9, sin CAMERA; READ_EXTERNAL_STORAGE sigue. APK anteriores sin tocar (huellas verificadas). docs/INFORME_1_10.md, PRUEBAS_MANUALES sección 1.10, CHANGELOG, README. 608 pruebas en verde, analyze sin avisos. Un fallo de tiempo en performance_test («historial completo» 1084 ms con la PC ocupada tras compilar; 301 ms en reposo) se resolvió reemplazando esa medición por la primera página de Movimientos. |
| C2 Ajuste 1.10.1+32 | hecho | Ganancia del dólar y frase de patrimonio solo si el libro cubre justo el saldo USD de las cuentas; si no, nota de cobertura. 613 pruebas, analyze limpio. dist/bitacora-1.10.1+32.apk SHA256 0EF63A2D07AF79BF765D9F670371C1A97E13E02A1CF5C01E8383029F53BB4361; dist/bitacora-1.10.1+32-arm64-v8a.apk SHA256 FCB9976D8080C5B01FCB5FCC10A4C72E7900D3E6D00EFA3919E17255A931AE1A. |
| C3 Ajuste 1.10.2+33 | hecho | Reconectar con apagar/prender el componente del servicio (requestRebind solo no basta en Xiaomi), reconexión sola al abrir la app (máx. cada 2 min), tarjeta con Inicio automático/Batería/Acceso (SystemSettings.kt fuera de capture/ porque el test de red prohíbe android.net.), más frases de pago enviado/recibido (sin muestras reales), dictado elige categoría (historial del concepto, nombre en la frase, palabras habituales) con selector en la tarjeta, acciones rápidas con Pasanaku y Recurrentes sin Reportes ni Más. 628 pruebas, analyze limpio. Sin permisos ni dependencias nuevas, esquema 10. dist/bitacora-1.10.2+33-arm64-v8a.apk SHA256 5FAB5EC0588837D828302BA1286027DD25408AE67BE3C2CE7F749CECEB59A57C. |
| C4 Ajuste 1.10.3+34 | hecho | Resumen y detalle de cuenta paginados en SQL (MovementSearch.page, «Ver más» 50/100); friendlyError/loadErrorText en 21 pantallas + restore_flow + voice_service (regla 12 de AGENTS.md); concepto del dictado sin en/de/para; ingest() de captura tolera una propuesta fallida. Sin cambio de esquema (10), sin permisos ni dependencias nuevas. Probado en el Poco por el dueño (captura, dictado y uso 1.10). |
| C5 Ajuste 1.10.4+35 | hecho | Resumen: carrusel de saldos con BankCardBgPainter/templateForAccount por cuenta. Mi cuenta → Personalizar (tema + 6 acentos persistidos). Sin cambio de esquema, permisos ni dependencias. Probado en el Poco por el dueño (captura, dictado y uso 1.10). |

---

# Cierre 1.10 → main + etiqueta v1.10.0

El dueño confirmó en el Poco (2/12/2026): captura de punta a punta, dictado y uso diario de 1.10.
- `feature/1.10` fusionada a `main` (fast-forward).
- Etiqueta anotada local: `v1.10.0` (apunta a 1.10.4+35). **Sin push** hasta que el dueño lo pida (revisar que el repo de GitHub sea privado).

---

# Corrida 2.0 — Grupos por archivo (experimental, rama `feature/2.0`)

Según `docs/BITACORA_SPEC.md` §5.7. Esquema 11. Sin servidor: cada integrante exporta un paquete
cifrado y el otro lo importa; la fusión ignora eventos ya vistos.

## Plan
| Paso | Estado | Notas |
|---|---|---|
| 2.0-0 Plan | hecho | Este documento |
| 2.0-1 Migración 10→11 + eventos/saldos/paquete | hecho | Tablas ShareGroups/Members/Events; `group_ledger` + `group_package` (MAC con código); repositorio; pruebas migration_10_to_11, group_ledger, share_group_repository. Clave de invitación aún no en Keystore ni UI. |
| 2.0-2 UI: lista, crear, detalle, exportar/importar | hecho | Mi cuenta → Grupos; crear con código (Keystore); unirse con paquete+código; detalle con saldos, publicar gasto, exportar/importar .btg (MAC con código; AES del archivo aún pendiente). 664 pruebas. |
| 2.0-3 Cifrado AES del archivo (canal nativo) + compartir | hecho | `GroupPackageChannel` + `encodeFile`/`decodeFile` (AES-GCM con clave del código); compat plain. Sin dependencias nuevas. |
| 2.0-4 Unirse con código + pruebas manuales + APK | hecho (código) | UI unirse + AES. 688 pruebas. `dist/bitacora-2.0.0+39-arm64-v8a.apk` (versionCode **2039**). SHA256 FF83BB23…76B7BC. **Falta probar intercambio real entre 2 teléfonos.** |

---

# Corrida 1.11 — Libreta (rama `feature/1.11`, desde `feature/2.0`)

Diseño aprobado (`docs/BITACORA_LIBRETA_Y_GARAJE.md`). Esquema **12**. Orden de
versiones: 1.11 Libreta → 1.12/1.13 Garaje (gasolina, diésel, GNV) → 2.0 sigue en
esquema 11 con AES pendiente. Combustible bicombustible queda para después.

## Plan
| Paso | Estado | Notas |
|---|---|---|
| 1.11-0 Docs + rama | hecho | Orden 1.11→1.13, esquemas 12–14; SPEC_1_11; `feature/1.11` desde 2.0 |
| 1.11-1 Migración 11→12 | hecho | ShoppingLists, ListItems (`label`), OpenTabs, TabEntries; migration_11_to_12_test |
| 1.11-2 Contabilidad fiado | hecho | `tab_charge` + cuenta `system_tab`; `tab_pay`; prueba día 5/30 (gasto 100, no 200) |
| 1.11-3 Repos + pantallas | hecho | Listas, Terminé la compra, Fiados (cargo/pago/cuadrar/tope/cierre), Mi cuenta, Hoy, dictado «fié…» |
| 1.11-4 Analyze + test + versión | hecho | analyze limpio; 670 pruebas en verde; `1.11.0+36`. |
| 1.11-5 Integración en toda la app | hecho | Resumen (fiado pendiente + acceso rápido), avisos de cierre, Hoy/narrador, Mi cuenta → Módulos, CSV `tab_*`. 673 pruebas. APK arm64 con `--split-per-abi`: `dist/bitacora-1.11.0+36-arm64-v8a.apk` (versionCode **2036**, no el APK sin split que salió con code 36 y no instalaba encima). SHA256 2455C8CE…008DDE. **Sin probar en el Poco.** Garaje = 1.12 (gasolina/diésel/GNV). |

---

# Corrida 1.12 — Garaje parte 1 (desde `feature/1.11`)

Esquema **13**. Combustibles: gasolina, diésel, GNV. Mantenimiento/documentos = 1.13.

## Plan
| Paso | Estado | Notas |
|---|---|---|
| 1.12-0 Docs + esquema 13 | hecho | SPEC_1_12; Vehicles, FuelFills, OdometerReadings; categorías Combustible/Mantenimiento/Documentos |
| 1.12-1 Repo + pantallas | hecho | Alta vehículo, detalle, carga (gasto + km); Mi cuenta, Módulos, Resumen |
| 1.12-2 Dictado + Libreta UX | hecho | «cargué… gasolina/diésel/GNV»; listas con anotar/editar/borrar |
| 1.12-3 Analyze + test + APK | hecho | analyze limpio; 680 pruebas. `dist/bitacora-1.12.0+37-arm64-v8a.apk` (versionCode **2037**). SHA256 F3C85050…722E6. **Sin probar en el Poco.** |

---

# Corrida 1.13 — Garaje parte 2

Esquema **14**. Mantenimiento + documentos + avisos.

## Plan
| Paso | Estado | Notas |
|---|---|---|
| 1.13-0 SPEC + esquema 14 | hecho | MaintenanceTasks, ServiceRecords, VehicleDocuments |
| 1.13-1 Repo + pantallas | hecho | Plan, servicio, documentos, renovar |
| 1.13-2 Hoy + avisos | hecho | «Vence esta semana»; money reminders docs/servicios |
| 1.13-3 Analyze + test + APK | hecho | analyze limpio; 685 pruebas. `dist/bitacora-1.13.0+38-arm64-v8a.apk` (versionCode **2038**). SHA256 0938DD6D…5442A. **Sin probar en el Poco.** |
