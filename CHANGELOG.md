# Cambios

Solo lo que ve quien usa la app. Las decisiones técnicas están en `docs/PROGRESO.md`
y los informes por versión en `docs/INFORME_*.md`. Nada de lo marcado aquí se
probó todavía en el Poco X8 Pro salvo que lo diga: la lista de pruebas está en
`docs/PRUEBAS_MANUALES.md`.

## 1.9.0+30 — Cierre de calidad

Sin funciones nuevas.

- Resumen del mes y edición de un movimiento ya no cargan todo el historial:
  con 20.000 movimientos las consultas de Resumen, Hoy, Reportes y Dólares
  responden en menos de 100 ms en la computadora (`test/performance_test.dart`).
- Eliminar un espacio pide confirmación.
- «Categorías» usa los colores del tema (se leía mal en modo oscuro).
- La versión de release no escribe mensajes de depuración.
- Prueba de rendimiento con 20.000 movimientos.

## 1.8.0+29 — Compartir (esquema 10)

- **Cobrar por WhatsApp**: «Recordar» en un préstamo que te deben (vencido o por
  vencer) y en «Hoy». El texto se puede editar y solo sale al tocar «Compartir»
  (menú del teléfono).
- **Dividir una cuenta**: en un gasto nuevo, «Dividir con…». Se guarda tu parte
  como gasto y las partes de los demás como préstamos ligados.
- **Pasanaku** (opcional, en Mi cuenta): cuaderno de cuotas y turnos de 5, 10,
  12 personas u otro número (2 a 30). No mueve dinero; avisa el día anterior a
  cada cuota y a tu cobro.

## 1.7.0+28 — Espacios, metas, dólares y recibos (esquema 9)

- **Espacios** (Personal, negocio…): selector y filtro solo si hay más de uno.
- **Metas** con ritmo («A este ritmo llegas en {mes}») y «Apartar» (no mueve
  dinero).
- **Libro de dólares**: lotes con su tipo de cambio, venta por orden de compra
  (FIFO), ganancia o pérdida y diferencia con tus cuentas.
- **Recibos por foto** (hasta 3 por movimiento), cifrados en el teléfono; el
  respaldo puede incluirlos.

## 1.6.0+27 — Captura automática (esquema 8)

- Lee las notificaciones de tus bancos y billeteras **sin red** y propone
  movimientos para que los confirmes. Se activa a mano, con modo diagnóstico y
  fila en «Salud de alarmas».

## 1.5.3+26 — Cierre del día

- Pregunta de cierre en «Hoy», ajuste en Mi cuenta y pantalla de cierre.

## 1.5.2+25 / 1.5b — Avisos y dictado

- Avisos de dinero (canal propio, máximo 3 al día): préstamos que vencen,
  presupuesto al 80 %, tipo de cambio viejo.
- Dictado de movimientos con tarjeta de confirmación.
- Permisos al primer uso; sin pantalla blanca tras una alarma; restauración
  guiada con el código de recuperación.

## 1.5a — «Hoy»

- Pantalla «Hoy», movimientos recurrentes y el resumen en palabras.

## 1.4 — Confianza

- Respaldo cifrado y código de recuperación, interés opcional de cuentas de
  banco, tipo de cambio (oficial y paralelo, con consulta opcional al BCB).
