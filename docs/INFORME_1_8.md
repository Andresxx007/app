# Informe 1.8 — compartir: cobrar, dividir y pasanaku

APK: `dist/bitacora-1.8.0+29.apk` · SHA256 `69AE948BC137B83D058F241B474C69C05E6224EE87468851DE2E3786F3499385`
Rama: `feature/1.8` (sale de `feature/1.7`) · esquema 10 · `flutter analyze` sin avisos ·
`flutter test`: 512 pruebas en verde.

Leyenda: ✅ verificado con pruebas ejecutadas · ⚠️ no probado en teléfono real (solo pruebas en la PC)
· ❌ no hecho.

## Criterios de la sección 5.6 del spec

| Criterio | Estado | Cómo se comprobó |
|---|---|---|
| El mensaje de cobro se abre en el menú de compartir con el texto correcto y sin enviarse solo | ✅ texto y que no sale nada hasta «Compartir» · ⚠️ menú del teléfono | `collection_test` (8): texto de la sección 6, hoja editable, `FakeSharer` vacío hasta tocar «Compartir», 160 % y oscuro. El menú real (`SharePlus`) solo corre en el Poco. |
| «Recordar» en «Hoy» solo en cobros vencidos; en el detalle si vence en 7 días | ✅ | `collection_test` (matriz de `canRemindLoan`, fila de «Hoy») |
| Dividir 100 entre 3 reparte 33,34 / 33,33 / 33,33 | ✅ | `split_test`: además 0,01 entre 3 = 0,01 / 0 / 0; 1.000 entre 7; la suma es el total para 1–400 centavos entre 1–12 personas |
| Reparto por montos que no suman se rechaza y no deja guardar | ✅ | `split_test` (validación) y `split_test` (hoja: «Faltan 10,00 para llegar al total», «Listo» apagado) |
| Los préstamos creados al dividir se ven en Préstamos y se cierran al cobrarlos | ✅ | `split_test` (repositorio): `watchLoans`, cobro y cuenta |
| Mi parte queda como gasto; la cuenta baja el total | ✅ | `split_test`, `split_form_test` (formulario completo) |
| Al editar o eliminar el gasto se avisa de los préstamos ligados y no se borran | ✅ editar (prueba de pantalla) y repositorio · ⚠️ el diálogo de eliminar no tiene prueba automática | `split_form_test`, `split_test` (borrar y «Deshacer» devuelve el vínculo) |
| (Pasanaku) 8 participantes, turno 3, cuota semanal de 100: cobro de 800 en la fecha de la ronda 3 | ✅ | `pasanaku_test`: ronda 3 = inicio + 14 días, cobro Bs 800,00; `pasanaku_widgets_test` lo muestra |
| (Pasanaku) 5, 10, 12 u otro número (2–30) | ✅ | `pasanaku_test`, `pasanaku_widgets_test` |
| (Pasanaku) no mueve dinero; el aviso está escrito | ✅ | `pasanaku_test` (crear no crea movimientos), pantallas con el texto exacto |
| Prueba de migración 9 → 10 en verde | ✅ | `migration_9_to_10_test` (5); `restore_regression_test` cubre esquemas 5–9 hacia 10 |
| Sin permisos nuevos | ✅ | `aapt2 dump badging`: lista idéntica a la de 1.7.0+28 |
| Letra al 160 % | ✅ hojas y formularios nuevos | `collection_test`, `split_test`, `pasanaku_widgets_test` |
| Menú de compartir, avisos del día anterior y todo lo de pantalla en el Poco | ⚠️ no probado en teléfono real | `docs/PRUEBAS_MANUALES.md` § 1.8 |

## Qué se construyó

- **Cobrar por WhatsApp**: botón en el préstamo vencido o por vencer (7 días) y «Recordar» en «Hoy».
  El texto es el de la sección 6 con la fecha en que se prestó; se edita y solo sale al tocar
  «Compartir» (menú del sistema, sin API de WhatsApp, sin permisos).
- **Dividir una cuenta**: «Dividir con…» en un gasto nuevo. Nombres escritos a mano, sin contactos.
  Partes iguales (el centavo sobrante va primero, a mí) o por montos que sumen el total. Mi parte
  queda como el gasto; cada persona queda como préstamo prestado con `sourceTransactionId`. El
  detalle se ofrece para compartir.
- **Pasanaku** (opcional): Mi cuenta → «Pasanaku». Cuaderno con rondas por frecuencia, mi turno, cuánto
  cobro (cuota × participantes), confirmar pago y cobro (con movimiento solo si hay cuenta y el usuario
  lo deja marcado), recordatorio por el menú de compartir y avisos a las 09:00 del día anterior.

## Lo que cambió respecto a lo pedido (y por qué)

- **Pasanaku sí se construyó.** El prompt maestro decía «no se construye»; tu mensaje pidió que
  sea de 5, 10 o 12 personas, opcional. Atajos 5/10/12 y «Otro número» (2–30). «Opcional» =
  no aparece nada hasta crearlo (solo la fila en Mi cuenta).
- **Dividir**: el gasto guardado es solo **mi parte**; cada préstamo descuenta lo suyo de la cuenta con
  su movimiento «Préstamo a …». Así de la cuenta sale el total pagado y Reportes cuenta únicamente lo
  mío. Mi parte debe ser mayor que cero; quien queda en 0,00 no genera préstamo. Los préstamos nacen
  sin fecha de vencimiento.
- **Fecha del mensaje de cobro** = fecha en que se prestó (el spec no dice cuál).
- **Pasanaku, esquema 10**: se agregó la columna `collection_transaction_id` a `PasanakuRounds` dentro
  del esquema 10 (aún sin publicar) para guardar el movimiento del pago y el del cobro de mi turno.
  No se tocó ninguna migración anterior.
- Riverpod 3 pausa los proveedores sin oyentes: para leer un préstamo desde «Hoy» se escucha mientras
  se lee (arreglo propio de este paso).

## Riesgos que quedan para el Poco

1. Menú de compartir: elegir WhatsApp y que el texto llegue completo (acentos, ««», saltos de línea).
2. Avisos del pasanaku: dependen de las alarmas de HyperOS (ver «Salud de alarmas»).
3. El diálogo de eliminar un gasto con préstamos ligados no tiene prueba automática.
4. No se valida saldo al anotar la cuota de un pasanaku como gasto.

## Dependencias nuevas

Ninguna en la 1.8 (siguen `image_picker` e `image` de la 1.7).
