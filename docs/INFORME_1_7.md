# Informe 1.7 — espacios, metas, libro de dólares y recibos

APK: `dist/bitacora-1.7.0+28.apk` · SHA256 `465193CE8A8B6A177B5A665732702DD2539E92986EE43C21D23F89A54AAE31FD`
Rama: `feature/1.7` · esquema 9 · `flutter analyze` sin avisos · `flutter test`: 433 pruebas en verde
· 7 pruebas JVM (Kotlin) del cifrado en verde.

Leyenda: ✅ verificado con pruebas ejecutadas · ⚠️ no probado en teléfono real (solo pruebas en la PC)
· ❌ no hecho.

## Criterios de la sección 5.4 del spec

| Criterio | Estado | Cómo se comprobó |
|---|---|---|
| Migración 8 → 9 sin perder datos, todo en «Personal» | ✅ | `migration_8_to_9_test` (5) |
| Restaurar respaldos de los esquemas 5, 6, 7, 8 y uno nuevo (9) | ✅ en la PC · ⚠️ en teléfono | `restore_regression_test` (5): conteos y saldo iguales, `integrity_check` ok, sin claves foráneas rotas. El cifrado SQLCipher del respaldo solo corre en el teléfono. |
| Espacios: filtro en Resumen/Movimientos/Reportes, selector, archivar | ✅ lógica · ⚠️ pantalla | `spaces_test` (15), `spaces_widgets_test` (3) |
| Reportes por espacio | ✅ (consultas con `spaceId`) · ⚠️ | `spaces_test` |
| Metas: frase «A este ritmo llegas…» con 3 casos a mano | ✅ | `goal_projection_test` |
| «Apartar» descuenta de «Hoy» sin mover saldos | ✅ | `goals_test`, `goals_widgets_test` |
| Libro de dólares FIFO y diferencia con las cuentas | ✅ | `fx_lots_test` (11), `fx_ledger_test` (13) |
| 3 casos a mano del libro | ✅ | `fx_lots_test` (ver `PROGRESO.md`) |
| Foto de 4 MB → menos de 400 KB | ✅ | `receipts_test`: foto de 3264×2448 de más de 4 MB queda en menos de 400 KB (1280 px, JPEG 70) |
| Al abrir el recibo se descifra la misma imagen | ✅ con cifrado de prueba · ⚠️ con el Keystore | `receipts_test`; AES-GCM real: `ReceiptCryptoTest` (JVM, clave de software) |
| Archivo manipulado falla con mensaje claro y sin cerrar la app | ✅ | `receipts_test`, `receipts_widgets_test`, `ReceiptCryptoTest` |
| Máximo 3 recibos por movimiento | ✅ | `receipts_test`, `receipts_widgets_test` |
| Deshacer un borrado devuelve el recibo; los archivos se limpian después | ✅ | `receipts_test` |
| Respaldo SIN recibos: sin fotos ni filas de recibos | ✅ | `receipts_backup_test` |
| Respaldo CON recibos y restauración en otro teléfono (se vuelve a cifrar) | ✅ simulado · ⚠️ en teléfono | `receipts_backup_test` (otra clave de cifrado: las fotos abren con la nueva y no con la vieja) |
| «Incluir recibos» apagado por defecto, con tamaño estimado | ✅ pref · ⚠️ pantalla | `receipts_backup_test` (preferencia); texto del tamaño en `respaldo_screen` sin prueba de pantalla |
| «Probar restauración» cuenta espacios, lotes, aportes y recibos | ✅ | `receipts_backup_test` |
| Sin permisos nuevos (no CAMERA) | ✅ | `aapt2 dump permissions`: idéntico al de 1.6.0+27 |
| Letra al 160 %, claro y oscuro | ✅ en las pantallas con prueba de widgets | ver cada `*_widgets_test` |
| Cámara/galería, Keystore, compartir en el Poco | ⚠️ no probado en teléfono real | `docs/PRUEBAS_MANUALES.md` § 1.7 |

## Lo que cambió respecto a lo pedido (y por qué)

- **Cifrado de recibos**: AES-256-GCM en Kotlin; clave del Keystore; formato `[versión][IV][texto+etiqueta]`;
  la versión va autenticada.
- **Recibos en el respaldo**: el archivo del respaldo ya va cifrado con el código de recuperación, así
  que las fotos viajan **descifradas dentro** de él (tabla temporal `receipt_blobs`) y se vuelven a cifrar
  con la clave del teléfono que restaura. Sin eso, un teléfono nuevo no podría abrirlas. Con «Incluir
  recibos» apagado (por defecto) el respaldo no lleva ni fotos ni filas.
- El respaldo guarda `receipt_blobs` solo dentro del archivo; al restaurar esa tabla no pasa a la base viva.
- **Libro/Reportes**: la regla «separar lo ahorrado de lo que cambió el dólar» en patrimonio/Reportes **no
  se construyó**; solo está en la pantalla Dólares y en la frase de «Hoy».
- **Ventana de ritmo de metas** inclusiva (el seudocódigo del spec con `isAfter` dejaría fuera el primer
  aporte cuando la ventana nace en él).

## Riesgos que quedan para el Poco

1. Cámara: HyperOS puede matar la app al abrir la cámara. Si pasa, la foto se pierde (no se recupera con
   `retrieveLostData`; no se implementó). Se prueba tomando una foto con la app en uso normal.
2. Tiempo de reducir la foto en teléfono (Dart puro, en un hilo aparte): en la PC una foto de 8 MP tarda
   ~1–2 s; en el teléfono puede ser más. Anotar cuánto tarda.
3. Restauración con recibos en teléfono limpio (Keystore nuevo): solo se prueba ahí.
4. Los préstamos no tienen espacio: sus movimientos nacen en «Personal».

## Dependencias nuevas (avisar al dueño)

- `image_picker` (cámara/galería por el sistema).
- `image` (Dart puro) para reducir y comprimir.
