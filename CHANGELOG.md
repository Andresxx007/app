# Cambios

Solo lo que ve quien usa la app. Las decisiones técnicas están en `docs/PROGRESO.md`
y los informes por versión en `docs/INFORME_*.md`. Nada de lo marcado aquí se
probó todavía en el Poco X8 Pro salvo que lo diga: la lista de pruebas está en
`docs/PRUEBAS_MANUALES.md`.

## 2.0.1+40 — Personalizar y pantallas más claras

- **Personalizar**: vista previa en vivo, más colores (Lago, Altiplano) y
  tamaño de letra Normal / Cómodo / Grande.
- **Vacíos** de Libreta y Garaje con ilustración y mensaje claro.
- **Mi cuenta**: logo en el encabezado. Ajuste menor del botón día/noche.

## 2.0.0+39 — Grupos: paquete cifrado AES

- **Paquete .btg cifrado** con AES-256-GCM (clave del código de invitación):
  al exportar/compartir ya no va el JSON en claro.
- **Importar / unirse** abren paquetes cifrados; los paquetes viejos en claro
  siguen funcionando.
- Experimental: intercambio por archivo (WhatsApp), sin servidor.

## 1.13.0+38 — Garaje: mantenimiento y documentos

- **Plan de mantenimiento** por vehículo (aceite, frenos, etc.; editable).
- **Registrar servicio**: costo, km, taller; gasto en «Mantenimiento del auto».
- **Documentos**: SOAT, inspección, impuesto, licencia… con vencimiento.
- **Renovar**: nueva fecha y, si pagaste, gasto en «Documentos del auto».
- **Hoy**: «Vence esta semana»; avisos de dinero con tope diario.

## 1.12.0+37 — Garaje: vehículos y combustible

- **Mi cuenta → Garaje**: agrega tu auto o moto (gasolina, diésel o GNV).
- **Cargar combustible**: monto, litros/m³, kilometraje, tanque lleno y cuenta;
  queda como gasto en «Combustible» y suma al rendimiento cuando hay dos
  tanques llenos.
- **Dictado**: «cargué 100 de gasolina» abre el formulario de carga.
- **Resumen** y **Módulos**: acceso rápido a Garaje; puedes esconderlo.
- **Libreta**: anotar y editar ítems de la lista más simple (tocar el lápiz o
  mantener pulsado).

## 1.11.0+36 — Libreta: listas y fiados

- **Mi cuenta → Libreta**: listas de compra (casillas, precios opcionales,
  plantillas, compartir) y fiados con tiendas o personas.
- **El gasto cuenta al fiar**, no al pagar: anotas el cargo y el mes lo refleja;
  cuando pagas, baja el saldo de tu cuenta sin duplicar el gasto.
- **Terminé la compra**: registra si la pagaste o te la fiaron.
- **Hoy**: aviso «Fiados por cerrar» el día anterior y el día de cierre.
- **Dictado**: «fié 25 en la tienda de doña Rosa» abre la confirmación del cargo.
- **Resumen**: fila «Fiado pendiente» y acceso rápido a Libreta.
- **Avisos**: «Mañana/Hoy cierras en …» dentro del tope diario de 3.
- **Mi cuenta → Módulos**: puedes esconder Libreta (sin pantallas ni avisos).

## 1.10.4+35 — Tarjetas con color de banco y Personalizar

- **Resumen**: cada cuenta en el carrusel de saldos usa el mismo diseño y
  colores de su tarjeta de banco o billetera (ya no todas salen azules). La
  tarjeta «Todas tus cuentas» sigue con el color general de la app.
- **Mi cuenta → Personalizar**: modo Sistema / Día / Noche y seis colores de
  acento (Bitácora, Esmeralda, Uva, Rubí, Ámbar, Ónix) con vista previa.
  El color se guarda en el teléfono y se aplica a botones, enlaces y la tarjeta
  de saldo total.
## 1.10.3+34 — Búsquedas por páginas, errores en español y dictado más listo

- **Resumen y detalle de cuenta ya no cargan todo el historial**: con búsqueda o
  filtro, la base devuelve solo lo que coincide, de 50 en 50 (Resumen) o de 100
  en 100 (cuenta), con el botón «Ver más». La búsqueda sigue encontrando
  movimientos de cualquier fecha y se actualiza sola al anotar uno nuevo.
- **Mensajes de error amables**: cuando algo falla ya no se muestra el texto
  técnico («SqliteException…», «Exception: …»). Ves «No se pudo cargar.
  Inténtalo de nuevo.» o el aviso propio de la app. Los errores del dictado por
  voz también salen en español.
- **Dictado**: entiende el concepto aunque no digas «en»: «taxi 15», «pagué el
  taxi 15 bolivianos», «almuerzo 25 con efectivo ayer», «recibí sueldo 4500».
- **Captura automática**: si una notificación no se puede guardar, las demás
  se procesan igual y esa se reintenta después.
## 1.10.2+33 — Captura que se reconecta, dictado con categoría y accesos

- **«Reconectar» de la captura ahora funciona**: obliga a Android a soltar y
  volver a conectar el servicio (antes solo lo pedía, y Xiaomi lo ignoraba).
  Espera la respuesta y dice «Captura reconectada.» o, si no lo logró, «Android
  no la reconectó. Sigue los pasos de abajo.».
- **La app se reconecta sola** al abrirla o volver a ella si HyperOS soltó el
  servicio (como máximo una vez cada 2 minutos).
- **Nueva tarjeta «Para que el teléfono no la detenga»** en Captura automática,
  con botones directos a **Inicio automático** y **Batería**, y, si sigue
  desconectada, a **Acceso a notificaciones** (apagar y prender Bitácora).
- La captura entiende más formas de decir que salió dinero («Transferencia
  exitosa», «Yapeaste», «Pago enviado», «Realizaste», «Has pagado», «debitado»)
  y que entró («Has recibido», «te yapeó», «acreditado»). Son frases probables,
  no muestras reales: los pagos enviados siguen pendientes de muestras.
- **Dictado con categoría**: al dictar un gasto o ingreso se elige sola una de
  tus categorías: la que usaste antes con ese mismo concepto; si no, la que se
  nombra en la frase; si no, por palabras habituales («taxi», «pasaje» →
  Transporte; «almuerzo», «mercado» → Alimentación; «luz», «internet» →
  Servicios; «farmacia» → Salud…). La tarjeta trae un selector de categoría
  para cambiarla o elegir una si no se adivinó.
- **Acciones rápidas** en Resumen: Gasto, Ingreso, Transferir, Cuentas, Compras,
  Invertir, **Pasanaku** y **Recurrentes**. Se quitaron «Reportes» (sigue en Mi
  cuenta) y «Más».

## 1.10.1+32 — Ajuste del patrimonio

- La ganancia por el cambio del dólar y la frase «Sin esa ganancia, tu patrimonio
  sería…» solo se muestran cuando el libro de dólares cubre justo el saldo en
  dólares de tus cuentas. Si el libro cubre solo una parte, dice «Tu libro de
  dólares cubre X de Y» (o «tiene X y tus cuentas Y» si el libro es mayor).

## 1.10.0+31 — Candidata de uso diario (esquema 10, sin cambios)

- **Captura automática, completa**: los pagos que llegan como notificación de
  tus apps de banco ahora se convierten en propuestas. Aparecen en una bandeja
  **«Por confirmar»** (Mi cuenta → Captura automática, y una tarjeta en «Hoy»).
  Cada una se puede **Aceptar**, **Editar** o **Descartar**; nada se anota solo.
  Cada app marcada pregunta a qué cuenta corresponde. Si el pago es en dólares y
  la cuenta en bolivianos (o al revés), avisa antes de aceptar. La app aprende:
  el siguiente pago al mismo comercio llega con su categoría y su cuenta. El
  texto original de la notificación no se guarda. Sigue siendo experimental.
- **Interés mensual**: las propuestas de interés ahora salen en la misma bandeja.
- **Movimientos**: carga de 100 en 100 («Ver más»), con búsqueda y filtros en la
  base. Arriba muestra cuántos movimientos hay y los ingresos y gastos del
  filtro, por moneda.
- **Patrimonio**: si llevas el libro de dólares y guardaste un tipo de cambio,
  muestra «Ganancia por el cambio del dólar (no realizada)» con la fecha del
  cambio y cuánto sería tu patrimonio sin esa ganancia.
- **Primera apertura**: el registro dice en una línea qué es Bitácora; al crear
  tu primera cuenta en dólares te invita a guardar el tipo de cambio de hoy;
  «Resumen» te invita a registrar tu primer gasto.
- **Foto del recibo**: si Android cierra la app mientras sacas la foto, al volver
  a abrirla te ofrece agregar la foto que alcanzó a guardarse.
- **Legibilidad**: los textos de ayuda de los campos y el pie de la tarjeta de
  patrimonio tienen más contraste; la búsqueda global usa los colores del tema.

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
