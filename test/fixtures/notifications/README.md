# Notificaciones reales anonimizadas

Transcritas a mano desde capturas de pantalla del dueño (Poco X8 Pro, 24/11/2026).
Las capturas originales **no** se guardan en el repositorio.

Formato: un archivo por app, un bloque por notificación, separados por `---`.

- `app:` nombre que muestra Android en la cabecera de la notificación.
- `paquete:` nombre del paquete Android. `(?)` si no se conoce todavía.
- `título:` y `texto:` tal como se ven en la notificación **expandida**.
- `esperado:` lo que el extractor debe sacar (`monto moneda dirección | contraparte`).
  `dirección` es `recibido` o `pagado`. `—` si la notificación no trae contraparte.

Anonimización: nombres de personas → nombres falsos con el mismo orden
(apellidos-nombres o nombres-apellidos, igual que el original); números de
cuenta → ceros con la misma forma. Los montos son reales (Bs 1 y Bs 35).

`(?)` marca cualquier dato que no se lee con certeza en la captura.

Yolo Pago: el dueño confirmó que la contraparte es «sin nombre». El archivo trae
esa versión y la variante literal de la captura (texto que termina en «de»);
ambas deben dar el pago sin contraparte. Un pago sin contraparte es válido.

Limitaciones de las capturas:

- No muestran cómo Android separa el título del texto, ni si existe un texto
  expandido (EXTRA_BIG_TEXT) distinto del corto. Se asume título = línea en
  negrita y texto = párrafo de abajo.
- No muestran el nombre del paquete.
- Todas son pagos **recibidos**; no hay ningún ejemplo de pago **hecho**.
