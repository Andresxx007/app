# Pruebas manuales en el Poco X8 Pro

Marca cada casilla con `[x]` si funcionó. Si algo falla, anota debajo el mensaje exacto y adjunta una captura.

Antes de empezar:

- [ ] Hice un respaldo desde la app y lo copié **fuera del teléfono** (PC o nube).
- [ ] Instalé `dist/bitacora-1.5.3+26.apk` **encima** de la versión anterior (sin desinstalar).
- [ ] Al abrir, mis datos siguen intactos (saldos, movimientos, préstamos, agenda).

---

## 1.4 — Confianza (respaldo, recuperación, interés, tipo de cambio)

Respaldo y recuperación:

- [ ] Al crear una cuenta nueva, el código de recuperación se muestra una sola vez y no deja avanzar sin confirmarlo.
- [ ] «Probar restauración» dice que el respaldo está bien, sin tocar mis datos.
- [ ] Desinstalar → instalar → restaurar con archivo + código: la app queda usable y puedo entrar. *(Quedó en pausa: falló antes, ver nota al final.)*
- [ ] Con carpeta de respaldo elegida, adelanté el reloj 8 días, abrí la app y creó un respaldo nuevo sola (quedan como máximo 5).

Interés y dinero:

- [ ] Una cuenta nueva no genera interés si no lo activo.
- [ ] Ningún ingreso «Interés» aparece sin que yo lo confirme.

Tipo de cambio y exportación:

- [ ] «Consultar BCB» trae el tipo de cambio con su fecha.
- [ ] Con dólares guardados y un tipo de cambio de más de 3 días, Resumen avisa que lo actualice.
- [ ] Exportar CSV se abre bien en Excel (acentos, coma decimal).

Bloqueo:

- [ ] Bloqueo «Al instante»: al volver a la app pide la contraseña.
- [ ] Bloqueo «1 minuto».
- [ ] Bloqueo «5 minutos».

---

## 1.5a — «Hoy», recurrentes y resumen en palabras

- [ ] «Hoy» muestra solo las secciones que tienen algo (sin secciones vacías).
- [ ] «Hoy» abre rápido (menos de 1 segundo).
- [ ] Creé un pago recurrente mensual; aparece en «Pagos recurrentes».
- [ ] Un recurrente que vence hoy muestra «Ya pagué» / «Ya cobré» y al confirmarlo crea el movimiento.
- [ ] «Omitir» no crea ningún movimiento.
- [ ] Con presupuesto del mes, «Hoy puedes gastar» muestra un monto que tiene sentido.
- [ ] El resumen en palabras no muestra frases sin datos.
- [ ] Los montos usan coma decimal en todas partes (Resumen, Reportes, Hoy).

Arreglos 1.5.2:

- [ ] En la primera apertura salen los diálogos **del sistema** para notificaciones, batería y micrófono (no una pantalla propia).
- [ ] Tras sonar y detener una segunda alarma, la app **no** queda en pantalla blanca.
- [ ] Una alarma suena con el teléfono bloqueado y la app cerrada desde Recientes.

---

## 1.5b — Avisos de dinero, dictado y cierre del día

Dictado (micrófono en Resumen y en «Registrar gasto»):

- [ ] «gasté 20 en el mercado con efectivo» → tarjeta con 20 Bs, Mercado, cuenta Efectivo → Guardar.
- [ ] «3 almuerzos de 25» → tarjeta con el monto vacío y el aviso de que escuchó varios números.
- [ ] «compré 100 dólares a 11,80» → ofrece «Compra de dólares» y abre la transferencia llenada.
- [ ] «presté 300 a María» → abre el formulario de préstamo llenado.
- [ ] «gasté 1.500,50 en el alquiler» → 1.500,50 Bs.
- [ ] ¿Entendió bien los decimales al hablar?
- [ ] «Descartar» no guarda nada.
- [ ] Si el teléfono no tiene español para el dictado, lo dice claramente.

Avisos de dinero:

- [ ] Un préstamo que me deben con vencimiento mañana aparece como programado en Salud de alarmas → «Avisos de dinero».
- [ ] Al pagarlo completo, el número de avisos programados baja.
- [ ] Al pasar del 80 % del presupuesto de una categoría llega un aviso en ese momento.
- [ ] Con las notificaciones apagadas, «Hoy» muestra la franja con el botón «Ajustes» (y no insiste).
- [ ] El interruptor «Avisarme» en un pago recurrente funciona (sin él no llega el aviso del día anterior).

Cierre del día:

- [ ] Mi cuenta → «Aviso para cerrar el día»: lo activé y puse la hora unos minutos después.
- [ ] Anoté un movimiento y llegó «¿Cerramos el día? Anotaste 1 movimiento.».
- [ ] Tocar el aviso abre la pantalla «Cierre del día».
- [ ] Sin movimientos ese día, **no** llega el aviso.
- [ ] Tras 3 días de uso, «Hoy» preguntó una sola vez «¿Quieres un aviso para cerrar el día?».

Noche (teléfono bloqueado toda la noche):

- [ ] Sonó la alarma importante de la agenda.
- [ ] Llegó el aviso de dinero cerca de las 9:00.
- [ ] No llegaron más de 3 avisos de dinero en el día.

---

## Formato para pasar resultados

```
PRUEBAS 1.5.3+26 EN POCO X8 PRO
Restauración / migración (1.4 y 1.5a):
  Instalar encima, datos intactos: [ ]
  Desinstalar → instalar → restaurar con archivo + código: [ ]
  Bloqueo al instante / 1 min / 5 min: [ ] [ ] [ ]
Dictado:
  «gasté 20 en el mercado con efectivo»: [ ]
  «3 almuerzos de 25»: [ ]
  «compré 100 dólares a 11,80»: [ ]
  «presté 300 a María»: [ ]
  «gasté 1.500,50 en el alquiler»: [ ]
  ¿Entendió bien los decimales? [ ]
Avisos:
  Préstamo que vence mañana aparece como programado: [ ]
  Pagarlo lo cancela: [ ]
  Pasar del 80 % en una categoría: aviso inmediato: [ ]
Cierre del día:
  Activarlo, anotar un movimiento, llega el aviso: [ ]
  Tocarlo abre la pantalla de cierre: [ ]
Noche (teléfono bloqueado):
  Sonó la alarma importante: [ ]
  Llegó el aviso de dinero cerca de las 9:00: [ ]
  No pasaron de 3 avisos: [ ]
Qué falló (mensaje exacto y captura):
```

Nota: la restauración manual con código quedó en pausa por decisión del dueño (fallaba «con espacio y sin espacio»). Se anota el resultado igual, pero no bloquea la 1.5b.

---

# 1.6a — Captura automática (APK 1.6.0+27)

Esta entrega NO propone ni registra movimientos. Sirve para comprobar que el servicio
sobrevive en el Poco y para juntar ejemplos reales de cómo llegan los avisos de tus bancos.

Instalación y permiso:

- [ ] Instalar encima de la 1.5.3 conserva todos los datos (esquema 7 → 8).
- [ ] Mi cuenta → «Captura automática» abre la pantalla con el texto «Bitácora leerá solo las notificaciones de las apps que elijas…».
- [ ] «Activar captura» te lleva a los ajustes del sistema; al activar el acceso y volver, dice «Captura activa».
- [ ] Salud de alarmas muestra la fila «Captura activa» con «Escuchando…».

Lista de apps (usa tus apps reales: Banco Económico, BNB, GanaMóvil, BISA, Yape, Yolo Pago):

- [ ] Hacer que cada app publique una notificación y ver que aparece en la lista.
- [ ] Anotar si algún nombre sale como «com.…» (paquete) en vez de nombre. Anotar el paquete exacto.
- [ ] Marcar solo las apps de dinero; las demás quedan sin marcar.

Modo diagnóstico (copiar el resultado y pasárselo al asistente):

- [ ] «Encender modo diagnóstico» muestra la franja amarilla también en Resumen, Agenda, etc.
- [ ] Pagar o recibir Bs 1 con cada app y ver la notificación en la pantalla.
- [ ] «Copiar»: los números de 6 o más cifras salen en ceros; cambiar a mano los nombres de personas.
- [ ] Se apaga solo a los 30 minutos (franja desaparece).
- [ ] Cerrar la app desde Recientes y abrirla: el diagnóstico quedó apagado.

Supervivencia (lo más importante):

- [ ] Dejar el teléfono 3–4 horas bloqueado. Al volver, Salud de alarmas sigue en «Escuchando» y «Última notificación vista» es reciente.
- [ ] Reiniciar el teléfono, SIN abrir Bitácora. Hacer que una app marcada publique algo. Abrir Bitácora: «Captura activa» y «Última notificación vista» es de después del reinicio.
- [ ] Si dice «El teléfono detuvo el servicio»: tocar «Reconectar». Anotar si funcionó y cuánto tardó en pasar.

Desactivar:

- [ ] «Desactivar y borrar» pide confirmación, deja la captura en «Desactivada» y borra la lista de apps.
- [ ] Al volver a activar, la lista empieza vacía.

Ejemplos de pago HECHO (hacen falta, solo tenemos recibidos): pagar Bs 1 entre tus propias cuentas con cada app y copiar el diagnóstico.

Formato para pasar resultados:

```
PRUEBAS 1.6.0+27 EN POCO X8 PRO
Instalar encima, datos intactos: [ ]
Permiso concedido y «Captura activa»: [ ]
Apps que aparecieron (nombre → paquete):
Diagnóstico copiado (pegar aquí, nombres cambiados):
3–4 horas bloqueado, sigue escuchando: [ ]
Tras reiniciar, vio la notificación: [ ]
«Reconectar» hizo falta: [ ] (cuánto tardó)
Qué falló (mensaje exacto y captura):
```

---

## 1.7 — Espacios, metas, libro de dólares y recibos (`dist/bitacora-1.7.0+28.apk`)

Antes: respaldo hecho y copiado fuera del teléfono; instalar **encima** (sin desinstalar). Al abrir, mis cuentas y movimientos siguen igual y todo quedó en el espacio «Personal».

Espacios:

- [ ] Mi cuenta → Espacios: solo aparece «Personal». Creo uno nuevo («Pris Studio»); no me deja repetir el nombre.
- [ ] Con dos espacios, el formulario de movimiento muestra el selector y Resumen/Movimientos muestran el filtro «Todo / Personal / …».
- [ ] Registro un gasto en el espacio nuevo: «Personal» no lo cuenta y «Todo» sí.
- [ ] Un espacio con movimientos se archiva (no se borra) y el filtro vuelve a «Todo».

Metas:

- [ ] En una meta con aportes, sale «A este ritmo llegas a «meta» en {mes}.» y el mes tiene sentido.
- [ ] Activo «Apartar»: «Hoy» baja lo que puedo gastar y dice «Apartar no mueve tu dinero». Mis saldos no cambian.
- [ ] Una meta sin aportes recientes no inventa una fecha.

Libro de dólares (Mi cuenta → Dólares):

- [ ] Anoto una compra de dólares con su tipo de cambio; sale en el libro con su lote.
- [ ] Compro en dos lotes con tipos distintos y vendo parte: la ganancia coincide con mi cuenta hecha a mano.
- [ ] Muestra la diferencia entre el libro y mis cuentas en dólares sin corregirla sola.
- [ ] Sin tipo de cambio guardado no inventa ganancia.

Recibos (esta parte solo se prueba en el teléfono):

- [ ] Gasto nuevo → «Agregar recibo» → «Tomar foto»: abre la cámara del sistema (sin pedir permiso de cámara). Guardo y el movimiento muestra un clip.
- [ ] «Elegir de la galería» también funciona.
- [ ] Abro el recibo: se ve la foto; «Compartir» abre el menú del teléfono; «Eliminar» pide confirmación.
- [ ] Con 3 recibos, el botón dice «Ya tiene 3 recibos».
- [ ] Elimino un movimiento con recibo y toco «Deshacer»: vuelve con su foto.
- [ ] Respaldo → «Incluir recibos» viene apagado y dice cuánto pesarían. Lo enciendo, respaldo, desinstalo, instalo, restauro con archivo + código: las fotos abren.
- [ ] Con «Incluir recibos» apagado, restaurar deja los movimientos sin fotos (y sin errores).
- [ ] «Probar restauración» muestra espacios, lotes, aportes y recibos del archivo.

```
PRUEBAS 1.7.0+28 EN POCO X8 PRO
Instalar encima, datos intactos: [ ]
Cámara abre sin pedir permiso: [ ]
Tiempo de guardar una foto de cámara (segundos): 
Restaurar en teléfono limpio con recibos: [ ]
Qué falló (mensaje exacto y captura):
```

## 1.8 — Compartir: cobrar, dividir y pasanaku (`dist/bitacora-1.8.0+29.apk`)

Cobrar por WhatsApp (el menú de compartir solo se prueba en el teléfono):

- [ ] Un préstamo que me deben, vencido o que vence en 7 días: sale «Recordar por WhatsApp». Uno al día, cerrado o que yo debo, no lo muestra.
- [ ] Lo toco: el texto dice «Hola {nombre}, te escribo para recordarte los Bs {monto} que quedaron pendientes del {fecha}. ¿Cuándo puedes hacerme la transferencia? Gracias.» y lo puedo editar.
- [ ] «Compartir» abre el menú del teléfono. Elijo WhatsApp y el texto llega tal como lo dejé. Si cierro el menú, no se envía nada.
- [ ] En «Hoy», dentro de «Dinero que vence», un cobro vencido tiene el botón «Recordar»; uno por vencer o uno que yo debo, no.

Dividir una cuenta:

- [ ] Gasto nuevo de Bs 100 → «Dividir con…» → agrego a Ana y a Luis → «En partes iguales» muestra Yo 33,34 / Ana 33,33 / Luis 33,33.
- [ ] «Por montos»: pongo 60 y 30; dice «Faltan 10,00 para llegar al total» y «Listo» queda apagado. Con 60 y 40 se habilita.
- [ ] Guardo: el gasto queda de Bs 33,34 (mi parte), la cuenta baja Bs 100 en total, y en Préstamos aparecen Ana y Luis con Bs 33,33 cada uno («Parte de una cuenta dividida»).
- [ ] Se abre «Detalle para compartir»; el texto lista a cada uno y pide la transferencia. No sale nada hasta tocar «Compartir».
- [ ] Cobro el préstamo de Ana desde Préstamos: se cierra y la cuenta sube Bs 33,33.
- [ ] Edito el gasto dividido: aviso gris con los nombres de los préstamos ligados. Lo elimino: el diálogo dice que los préstamos NO se borran. Toco «Deshacer»: el gasto vuelve.
- [ ] En un ingreso, o al editar, no aparece «Dividir con…».

Pasanaku (cuaderno opcional; no mueve dinero):

- [ ] Mi cuenta → «Pasanaku»: sin nada creado muestra el aviso «Este cuaderno no mueve dinero ni garantiza que los demás paguen.» y «Anotar mi pasanaku». En el resto de la app no aparece nada de pasanaku.
- [ ] Nuevo: nombre, 5 / 10 / 12 personas o «Otro número» (2 a 30; con 1 o 31 no deja guardar), cuota, cada semana / 15 días / mes, primera ronda y mi turno.
- [ ] Con 8 personas, turno 3, cuota Bs 100 semanal: el resumen dice «Cobrarás Bs 800,00» y mi ronda cae 14 días después de la primera.
- [ ] En el detalle: «Pagué mi cuota» → confirma. Sin cuenta, dice que no anota ningún movimiento. Con una cuenta elegida, la casilla «Anotar el gasto» viene marcada y, si la dejo, baja el saldo.
- [ ] «Cobré» solo aparece en mi ronda; anota Bs 800 en la cuenta. «Deshacer» pide confirmación y borra ese movimiento.
- [ ] «Recordar» en una ronda abre el texto editable y el menú de compartir.
- [ ] Toco «Cobra: Participante 2» y le pongo el nombre de la persona: se guarda.
- [ ] El día anterior a una cuota (09:00) llega «Mañana toca tu cuota del pasanaku…»; el día anterior a mi cobro, «Mañana te toca cobrar el pasanaku…». Una cuota ya marcada como pagada no avisa.
- [ ] Eliminar el pasanaku pide confirmación y deja los movimientos que ya anoté.

```
PRUEBAS 1.8.0+29 EN POCO X8 PRO
Instalar encima, datos intactos: [ ]
Menú de compartir abre y WhatsApp recibe el texto: [ ]
Dividir 100 entre 3 cuadra (33,34 / 33,33 / 33,33): [ ]
Pasanaku: aviso del día anterior llegó: [ ]
Qué falló (mensaje exacto y captura):
```
---

# 1.9 — Cierre de calidad (`dist/bitacora-1.9.0+30.apk`)

Sin funciones nuevas. Lo que importa es que **nada de lo anterior se rompió**. Antes: respaldo hecho y copiado fuera del teléfono; instalar **encima** de la 1.8 (misma firma).

- [ ] Abre sin pantalla blanca y con mis cuentas y movimientos intactos.
- [ ] Resumen, Hoy, Reportes y Dólares abren sin esperar (con mis datos reales, sin contar el primer arranque).
- [ ] Editar un movimiento antiguo lo abre al instante y guarda bien.
- [ ] Mi cuenta → Espacios → «Eliminar» en un espacio sin movimientos pide confirmación; «Cancelar» no lo borra.
- [ ] Mi cuenta → Categorías se lee bien en modo claro y en oscuro.
- [ ] Letra al 130 % y 160 % (Ajustes del teléfono): ninguna pantalla nueva (Espacios, Metas, Dólares, Dividir, Pasanaku, Recordar) desborda ni tapa un botón.
- [ ] Modo oscuro: Pasanaku, Dividir, Dólares y Recibos se leen sin esfuerzo.
- [ ] Respaldo → «Probar restauración» con el archivo de la 1.8 funciona; desinstalar → instalar → restaurar con archivo + código deja todo igual.
- [ ] Llevo dos días usándola: ningún aviso llegó repetido ni pasaron de 3 al día.

```
PRUEBAS 1.9.0+30 EN POCO X8 PRO
Instalar encima, datos intactos: [ ]
Resumen / Hoy / Reportes / Dólares abren sin esperar: [ ] [ ] [ ] [ ]
Letra al 160 % sin desbordes: [ ]
Restaurar en teléfono limpio: [ ]
Qué falló (mensaje exacto y captura):
```

---

# 1.10 — Candidata de uso diario (instala `dist/bitacora-1.10.2+33-arm64-v8a.apk`)

Lo nuevo de verdad es la **captura automática completa**. Hazla en este orden. Antes: respaldo hecho y copiado fuera del teléfono; instalar **encima** de la 1.9 (misma firma). Todo lo de esta lista está probado solo en la computadora: aquí se prueba en el teléfono.

Captura automática (en este orden):

- [ ] Instalo encima de la 1.9 con el respaldo hecho. Abre, pide mi PIN y mis cuentas y movimientos están intactos.
- [ ] Mi cuenta → Captura automática → activo la captura (el teléfono me lleva a dar el acceso a notificaciones; lo doy). Vuelvo y dice que está activa.
- [ ] Marco las apps de pago que uso. Cada app marcada me pregunta «¿A qué cuenta corresponde?» y elijo la cuenta (una en Bs para los bancos en Bs).
- [ ] Hago un pago de **Bs 1** entre mis propias cuentas (por ejemplo del banco a Yape) y espero la notificación del banco.
- [ ] Abro la app: en «Hoy» hay una tarjeta de pagos por confirmar con el conteo, y en Mi cuenta → Captura automática → «Por confirmar» aparece **una** propuesta con el monto (Bs 1,00), si salió o entró, y la contraparte.
- [ ] «Editar» me deja cambiar monto, cuenta, categoría y nota. «Aceptar» crea el movimiento y baja o sube la cuenta correcta en Bs 1. «Descartar» no crea nada.
- [ ] Si la notificación llegó dos veces o la app se cerró y reabrió, la propuesta **no** se repite.
- [ ] Si el pago es en dólares y la cuenta es en Bs, avisa y pide confirmar antes de aceptar.
- [ ] Hago un segundo pago al mismo comercio: la propuesta ya viene con la categoría y la cuenta que usé la vez anterior.
- [ ] Una notificación que no es un pago (promoción, código de seguridad) no crea nada.
- [ ] Desactivo la captura: pide confirmación y borra la cola y las cuentas por app; los movimientos ya aceptados siguen.
- [ ] Si una app de pago **no** reconoce mi notificación (propuesta sin monto o con el monto mal), activo el modo diagnóstico, repito con un pago de Bs 1 y mando la muestra sin datos personales.

Interés mensual:

- [ ] Una cuenta con interés activado: al llegar el día, la propuesta de interés sale en «Por confirmar» (y cuenta en la tarjeta de «Hoy»). «Aceptar» registra el interés; «Descartar» la ignora ese mes.

Movimientos (mejor con muchos movimientos reales):

- [ ] Abre rápido. Muestra 100 y al final «Ver más (N)» trae otros 100.
- [ ] Arriba dice «N movimientos» y los ingresos y gastos del filtro, por moneda. Cambio de cuenta, de tipo o de fechas y esas cifras cambian y cuadran con lo que veo.
- [ ] Buscar «super» o un monto («50») encuentra lo que debe; «ñandú» encuentra «Ñandú».
- [ ] Borro un movimiento y lo recupero con «Deshacer»: la lista y las cifras se corrigen solas.
- [ ] Exportar CSV exporta **todo** lo filtrado, no solo los 100 de la pantalla.

Patrimonio y dólares:

- [ ] Con compras en el libro de dólares y un tipo de cambio guardado, en Inversiones → «Patrimonio neto» sale «Ganancia por el cambio del dólar (no realizada): +/- …» con la fecha del cambio y la frase «Sin esa ganancia, tu patrimonio sería…». Solo sale si el libro cubre justo el saldo en USD de mis cuentas; si cubre menos, dice «Tu libro de dólares cubre … de …» y no muestra la ganancia. Sin tipo de cambio, o sin libro, no sale nada.
- [ ] La cifra coincide con la del libro de Dólares («Ganancia por el cambio»).

Primera apertura (mejor en un teléfono o perfil limpio):

- [ ] El registro dice «Bitácora guarda tus finanzas y tu agenda en este teléfono, cifradas. Sin cuenta ni internet.»
- [ ] Al crear mi **primera** cuenta en dólares (sin tipo de cambio guardado) sale «Para ver tus dólares en bolivianos, guarda el tipo de cambio de hoy.» con el botón que lleva a guardarlo; «Más tarde» lo cierra.
- [ ] En Resumen, con una cuenta y ningún movimiento, sale «Registra tu primer gasto. Puedes escribirlo o dictarlo.» y desaparece con el primer movimiento.

Foto del recibo (solo se prueba en el teléfono; depende de HyperOS):

- [ ] Agrego un recibo con la cámara. Si la app **no** se cierra, todo sigue como antes (la foto se guarda con el movimiento).
- [ ] Intento que HyperOS cierre la app con la cámara abierta (pocas apps abiertas ayuda poco; con muchas abiertas o con ahorro de batería agresivo). Si la app se cierra y vuelvo a abrirla (PIN), sale «Recuperamos la foto que tomaste. ¿Agregarla al movimiento?». «Agregar» la une al movimiento que editaba o abre un gasto nuevo con la foto; «Descartar» no guarda nada. Si nunca se cierra, esto no se pudo probar: lo anoto.

Legibilidad:

- [ ] Modo claro y oscuro: los textos de ayuda de los campos y el pie de la tarjeta de patrimonio se leen sin esfuerzo.

```
PRUEBAS 1.10.0+31 EN POCO X8 PRO
Instalar encima, datos intactos: [ ]
Captura: pago de Bs 1 aparece en «Por confirmar» con monto y dirección: [ ]
Captura: contraparte correcta / cuenta de la app correcta: [ ] [ ]
Captura: no se repite si reabro la app: [ ]
Movimientos: «Ver más» y cifras de arriba cuadran: [ ]
Patrimonio: ganancia por el dólar coincide con Dólares: [ ]
Foto perdida recuperada (o no pude provocarla): [ ]
Qué falló (mensaje exacto y captura):
```
---

# 1.10.2 — Captura que se reconecta, dictado con categoría y accesos (`dist/bitacora-1.10.2+33-arm64-v8a.apk`)

Se instala **encima** de la 1.10.1 (misma firma, no se pierde nada). Probado solo en la computadora.

Captura:

- [ ] Mi cuenta → Captura automática: con el acceso dado, aparece la tarjeta «Para que el teléfono no la detenga». «Inicio automático» abre la pantalla de inicio automático de Xiaomi (o la ficha de Bitácora); lo activo. «Batería» pide «Sin restricciones» (o abre la ficha); lo acepto. Bloqueo Bitácora en Recientes con el candado.
- [ ] Si sale «El teléfono detuvo el servicio», toco «Reconectar»: dice «Reconectando…» y en unos segundos «Captura reconectada.» y la tarjeta pasa a «Captura activa». Si dice «Android no la reconectó…», uso «Acceso a notificaciones», apago y prendo Bitácora, vuelvo y debe decir «Captura activa».
- [ ] Cierro la app (la quito de Recientes), espero 5 minutos, recibo un pago de Bs 1 y abro la app: sigue «Captura activa» (o se reconecta sola en unos segundos) y la propuesta aparece en «Por confirmar».
- [ ] Hago un pago **enviado** de Bs 1. Si no aparece en «Por confirmar», activo el modo diagnóstico, repito y te paso la muestra (sin datos personales): es lo que falta para entender los pagos enviados.

Dictado:

- [ ] «Gasté 15 en taxi» → la tarjeta trae Categoría «Transporte» con «Elegida por lo que dijiste. Puedes cambiarla.».
- [ ] «Almuerzo 25» → «Alimentación». «Pagué la luz 120» → «Servicios». «Farmacia 40» → «Salud».
- [ ] Cambio la categoría en la tarjeta y guardo. Vuelvo a dictar el mismo concepto: ahora trae la que elegí.
- [ ] «Gasté 10 en cosas» → «Sin categoría», y puedo elegir una del selector.

Acciones rápidas (Resumen):

- [ ] Se ven Gasto, Ingreso, Transferir, Cuentas / Compras, Invertir, Pasanaku, Recurrentes. No están «Reportes» ni «Más». Pasanaku abre el cuaderno de pasanakus y Recurrentes los pagos recurrentes. Con letra al 130 % se leen (se achican, no se cortan).

```
PRUEBAS 1.10.2+33 EN POCO X8 PRO
Reconectar funciona (o con apagar/prender acceso): [ ]
Captura sigue viva tras cerrar la app 5 min: [ ]
Pago recibido Bs 1 en «Por confirmar»: [ ]
Pago enviado Bs 1 en «Por confirmar» (o muestra de diagnóstico): [ ]
Dictado elige categoría (taxi / almuerzo / luz): [ ] [ ] [ ]
Acciones rápidas con Pasanaku y Recurrentes: [ ]
Qué falló (mensaje exacto y captura):
```

# 1.10.3 — Búsquedas por páginas, errores y dictado (`dist/bitacora-1.10.3+34-arm64-v8a.apk`)

1. **Búsqueda larga**: en Resumen, escribe una palabra de un movimiento muy
   antiguo. Debe aparecer. Si hay más de 50 coincidencias, sale «Ver más».
2. **Detalle de cuenta** con muchos movimientos: se ven 100 y «Ver más» carga
   otros 100. Buscar dentro de la cuenta solo muestra esa cuenta.
3. **Anotar un movimiento** con una búsqueda activa: el nuevo aparece sin salir.
4. **Dictado**: di «taxi 15», «pagué el taxi 15 bolivianos» y «almuerzo 25 con
   efectivo ayer». Cada uno debe traer concepto, monto y una categoría (o dejar
   el selector para elegirla).
5. **Dictado sin internet/sin servicio de voz**: el aviso debe estar en español,
   sin códigos como «error_network».
6. **Errores**: nunca debe verse texto en inglés ni nombres técnicos en un aviso.

# 1.10.4 — Tarjetas de banco y Personalizar (`dist/bitacora-1.10.4+35-arm64-v8a.apk`)

1. **Resumen**: con varias cuentas (BNB, Yape, efectivo…), el carrusel debe
   mostrar cada una con los colores de esa cuenta, no todas azules.
2. **Todas tus cuentas** (primera tarjeta si hay más de una) sigue con el color
   general de la app.
3. **Mi cuenta → Personalizar**: cambia Día/Noche y el color de acento; la
   vista previa y los botones deben actualizarse al instante.
4. Cierra y abre la app: el color de acento debe recordarse.
5. Fuente al 130 % y modo claro/oscuro: sin desbordes en Personalizar.
