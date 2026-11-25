# Informe de la app Bitácora

Documento de lectura para una persona o para otra IA que vaya a evaluar el producto. Describe lo que el código hace hoy, no una hoja de ruta. Fecha de corte: 23 de noviembre de 2026. Versión de la app: **1.3.6+19** (`pubspec.yaml`). Esquema de base de datos: **5**.

## 1. Idea

Bitácora es una aplicación Android personal, en español, pensada para Bolivia. Junta en un solo lugar tres cosas que la persona suele llevar en cuadernos o en varias apps:

- el dinero (cuentas en bolivianos y dólares, gastos, ingresos, transferencias, préstamos, inversiones y metas de compra);
- el tiempo (agenda, tareas y alarmas);
- las notas (texto y dictado por voz).

La promesa actual es que **todo queda en el teléfono**, cifrado, y funciona sin internet. No hay cuenta en un servidor, no hay varios usuarios en la nube y no hay sincronización entre aparatos. Si se cambia de teléfono, la única vía es un archivo de respaldo cifrado que la persona exporta a mano.

No está publicada como producto de pago. `publish_to: 'none'` en `pubspec.yaml`. No hay precios, anuncios, compras dentro de la app ni cobro por suscripción. El modelo de negocio, hoy, es ninguno: es una herramienta de uso propio. Cualquier lanzamiento a otras personas exigiría un servidor, cuentas en línea y una decisión comercial que este código todavía no tiene.

## 2. Qué no es

- No se conecta a bancos, a la ASFI ni a pasarelas de pago. Las tarjetas de banco en pantalla son dibujos (colores y nombre), no la cuenta real del banco.
- El interés de las cajas de ahorro es un cálculo interno, solo para cuentas marcadas como banco. No mueve dinero de verdad. Al cerrar el mes abona un movimiento llamado «Interés». No muestra tasas ni impuestos.
- No hay backend. No hay API HTTP, no hay Firebase, no hay Supabase, no hay usuarios remotos.
- El reconocimiento de voz usa el motor del teléfono (`speech_to_text`). El resto de los datos no sale del aparato, salvo cuando la persona comparte un respaldo o el sistema muestra una notificación.

## 3. Cómo está armada

Una sola app Flutter. La interfaz, la lógica y la base viven en el mismo proceso.

```
lib/
  main.dart                 arranque
  app/                      tema, modo claro/oscuro, router, ciclo de vida
  core/
    db/                     Drift + SQLCipher (tablas y migraciones)
    security/               contraseña, clave de la base, biometría, pantalla segura
    money/                  centavos, tipo de cambio, plantillas de tarjetas, interés interno
    notifications/          avisos y alarmas
    backup/                 exportar e importar respaldo
    providers.dart          base de datos y sesión
  features/                 pantallas por área (finanzas, agenda, notas, cuenta, bloqueo)
  shared/widgets/           piezas reutilizables (montos, tarjetas, teclado)
```

Capas, de arriba hacia abajo:

| Capa | Qué es aquí | Tecnología |
|---|---|---|
| Presentación | Pantallas y navegación | Flutter, Material 3, go_router |
| Estado | Datos que la pantalla observa | Riverpod (`StreamProvider`, `Notifier`) |
| Casos de uso | Repositorios por área | Dart, sin framework de red |
| Persistencia | Una base local cifrada | Drift sobre SQLCipher |
| Plataforma | Android | Alarmas, huella, Keystore, micrófono |

No hay frontend y backend separados. El «backend» es la base local más los repositorios. El «frontend» son las pantallas Flutter.

### Navegación

`go_router` con un guardia de sesión. Hasta que la persona no desbloquea, no entra al resto.

Estados de sesión (`AuthPhase`): splash, hace falta crear cuenta, base rota, bloqueado, desbloqueado.

Barra inferior (`HomeShell`), cinco pestañas que conservan su estado:

1. Resumen
2. Préstamos
3. Agenda
4. Notas
5. Mi cuenta

El resto (cuentas, movimientos, transferencias, reportes, inversiones, compras, respaldo, búsqueda) son rutas encima de esa barra. Lista completa en `lib/app/router.dart`.

Al volver de segundo plano, si pasaron más de 30 segundos, la app se vuelve a bloquear. La pantalla de alarma no se bloquea, para poder apagarla.

## 4. Tecnologías

| Uso | Paquete / herramienta |
|---|---|
| UI | Flutter (SDK Dart `^3.10`), Material 3 |
| Estado | flutter_riverpod 3 |
| Rutas | go_router 17 |
| Base | drift 2.28 + sqlcipher_flutter_libs + sqlite3 |
| Secretos | flutter_secure_storage (Android Keystore) |
| Contraseñas | PBKDF2-HMAC-SHA256, 120.000 iteraciones, paquete `crypto` |
| Huella / rostro | local_auth |
| Fechas y moneda | intl, locale `es_BO` |
| Gráficos | fl_chart |
| Alarmas que suenan con el teléfono bloqueado | paquete `alarm` |
| Avisos normales | flutter_local_notifications + timezone |
| Voz a texto | speech_to_text 7.4 |
| Elegir y compartir archivos | file_picker, share_plus |
| Preferencias (tema, marca de interés) | shared_preferences |
| Animación | flutter_animate |
| Tipografía | Manrope embebida en `assets/fonts` (no se descarga) |
| Iconos de launcher | flutter_launcher_icons |
| Tests | flutter_test |
| Generación Drift | drift_dev + build_runner |

Plataforma de entrega: **solo Android**, orientación vertical. El APK release se firma con un keystore local (`android/key.properties` + `.jks`). Sin esa firma el release no se construye a propósito. Versión de artefacto usada en pruebas: `build/app/outputs/flutter-apk/app-release.apk`.

## 5. Datos

Dinero siempre en **centavos enteros**. No se usa `double` para saldos. El tipo de cambio oficial o paralelo se guarda como entero × 10.000 (6,96 → 69600).

Tablas (`lib/core/db/database.dart`):

| Tabla | Qué guarda |
|---|---|
| Accounts | Efectivo, banco o billetera. Moneda BOB o USD. Saldo inicial, saldo declarado al conciliar, archivada o no. |
| Categories | Categorías de gasto e ingreso, con icono. |
| Transactions | Cada movimiento. Tipos: expense, income, transfer_in/out, loan_in/out, invest_in/out. Nota, fecha, categoría, grupo de transferencia, tipo de cambio usado. |
| Loans / LoanPayments | Préstamos prestados o recibidos, tasa en puntos básicos, pagos. |
| Investments / InvestmentValuations | Inversión simple, de rendimiento o cripto. Valor actual e historial. |
| PlannedPurchases | Meta de compra: precio objetivo y lo ahorrado. |
| ExchangeRates | Tipo de cambio propio, oficial o paralelo. |
| Budgets | Tope mensual por categoría. |
| Events | Cita o tarea. Aviso, repetición, importancia, enlace opcional a préstamo, compra o nota. |
| Notes | Texto, fecha, enlace opcional a un evento. |

El saldo de una cuenta no es una columna que se edita a mano en cada movimiento. Se calcula: saldo inicial más la suma con signo de sus movimientos. Borrar un movimiento revierte el efecto. Una transferencia son dos filas atadas por `transferGroup`.

Migraciones hasta la versión 5: color de tarjeta, interés de inversiones, iconos de categoría, limpieza de claves foráneas huérfanas e índices. El interés bancario interno **no** agregó columna: la marca de «hasta qué día ya se abonó» vive en preferencias del teléfono (`bank_yield_through_<id>`).

## 6. Qué hace cada función

### Entrada

- **Splash.** Abre la base. Si no hay cuenta, manda a crear una. Si hay cuenta, pide contraseña. Si la base no abre, manda a recuperar.
- **Registro.** Nombre, usuario, contraseña (mínimo 8 caracteres, letra y número) y, si el teléfono lo tiene, huella o rostro. Una sola cuenta por aparato.
- **Ingreso.** Usuario y contraseña, o biometría si se activó. Tras varios fallos hay espera. Al pasar la app a segundo plano más de 30 segundos, vuelve a pedir acceso.
- **Base rota.** Explica el fallo y permite restaurar un respaldo. No deja crear otra cuenta encima de un archivo dañado.

### Resumen

Pantalla de inicio del dinero. Saludo, tarjeta con el saldo (se puede ocultar), ingresos y gastos del mes en bolivianos, acciones rápidas (gasto, ingreso, transferir, compras, invertir, cuentas, reportes, más), últimos movimientos. Buscar por nombre o monto y filtrar por fechas. Al tocar un movimiento se ve el detalle. El botón «Movimiento» abre gasto, ingreso o transferencia.

Si el tipo de cambio sigue en los valores de ejemplo, ofrece fijarlo. Hay dos referencias, oficial y paralelo. Los totales mixtos Bs/USD usan la que la persona eligió.

### Cuentas

Alta de efectivo, banco o billetera, en Bs o USD, con últimos cuatro dígitos opcionales y color si es personalizada. Detalle: tarjeta visual, saldo calculado, saldo «según el banco» si se concilió, y la lista de movimientos con los mismos filtros. Desde ahí se registra un movimiento, se renombra o se archiva.

### Movimientos

Lista completa, filtros por tipo (gasto, ingreso, transferencia, préstamo), por cuenta, por rango de fechas y por texto o monto. Deslizar borra, con deshacer. Mantener pulsado un ingreso o gasto abre la edición. Transferencias y préstamos no se editan ahí: se borran enteros para no dejar una sola pata.

### Préstamos

A quién, si presté o me prestaron, moneda, capital, interés opcional, fechas. Registrar un pago o un cobro mueve dinero de una cuenta y baja el saldo del préstamo. Historial de cerrados.

### Inversiones

Posición simple, de rendimiento o cripto. Se puede descontar el dinero de una cuenta al crearla. El valor se actualiza a mano. Hay historial de valuaciones. No consulta precios de mercado.

### Compras planificadas

Nombre, precio objetivo, lo ahorrado y fecha. Es una meta, no una compra ejecutada en un banco.

### Presupuestos

Tope del mes por categoría. La pantalla marca si el gasto pasó el límite o se acercó.

### Reportes

Gráficos de gastos, flujo y portafolio a partir de lo ya registrado. No hay datos externos.

### Tipo de cambio

La persona escribe el oficial y el paralelo. No se descarga de internet.

### Agenda

Calendario de citas y tareas. Aviso minutos antes, alarma que puede sonar a pantalla completa, repetición, marcar hecho. Un aviso tocado abre el evento. Hay una pantalla de salud de alarmas por si faltan permisos de Android.

### Notas

Lista, escribir, y dictáfono (voz a texto del sistema). Una nota puede quedar ligada a un evento.

### Búsqueda

Un buscador que cruza notas, movimientos, eventos, préstamos y cuentas. Desde Resumen se puede abrir ya acotado a finanzas.

### Mi cuenta y ajustes

Perfil local, tema (sistema, día o noche), categorías, tipo de cambio, inversiones, reportes, compras, respaldo, privacidad y acerca de.

### Respaldo

Exporta un archivo `.db` cifrado con una contraseña de al menos 10 caracteres, distinta de la clave interna del teléfono, para poder abrirlo en otro aparato. Importar reemplaza la base local y comprueba que el esquema no sea más nuevo que el de la app. Si se olvida esa contraseña, el archivo no se abre.

### Interés interno de cuentas banco

Solo si el tipo de cuenta es `bank`. Al abrir la app, y al volver a primer plano, calcula el interés de los meses ya cerrados y, si hay al menos un centavo, inserta un ingreso con nota «Interés». La primera vez no reescribe el pasado: empieza desde el mes en curso. Efectivo y billeteras no entran. Fórmula en `lib/core/money/bank_yield.dart`: año de 360 días, 2 % anual en bolivianos hasta Bs 100.000 y 1,25 % sobre el excedente, 0,10 % en dólares, y el neto descuenta 13 %. Nada de eso se muestra en pantallas.

### Apariencia

Tema claro y oscuro, tokens de color en `lib/app/theme.dart`, fuente Manrope. Un botón sol/luna en Resumen y un selector en Ajustes. La elección se guarda.

## 7. Seguridad

Diseñada para un teléfono perdido o para alguien que copie el archivo de la base, no para un servidor.

| Control | Cómo está |
|---|---|
| Base en reposo | SQLCipher. El archivo es `bitacora_enc.sqlite`. La clave de 256 bits es aleatoria y vive en el Keystore, no es la contraseña de la persona. |
| Contraseña de entrada | No se guarda en claro. PBKDF2-HMAC-SHA256, 120.000 iteraciones, sal aleatoria. Cuentas viejas con un hash anterior se migran al entrar. Comparación en tiempo constante. |
| Intentos | Bloqueo temporal tras fallos repetidos. |
| Biometría | Opcional. No reemplaza la existencia de la contraseña. |
| Segundo plano | Rebloqueo a los 30 segundos. |
| Pantalla | Opción de impedir capturas (`FLAG_SECURE`), en Privacidad. |
| Respaldo portable | Otro cifrado, con contraseña elegida al exportar, para que el archivo sirva en otro teléfono. |
| Red | No hay tráfico de datos de negocio propio. El riesgo de red es el de los componentes del sistema (voz, notificaciones). |

Límites honestos:

- Quien desbloquea el teléfono y conoce la contraseña ve todo. No hay roles ni segundo usuario.
- La clave de la base y el hash de la contraseña están en el mismo aparato. Un atacante con root y tiempo no es el escenario que esto cierra por completo.
- El interés y las preferencias de tema no están dentro del SQLCipher; están en `shared_preferences`. No son el dinero, pero tampoco van cifradas con la misma clave.
- No hay borrado remoto ni cierre de sesión desde otro dispositivo, porque no hay cuenta en línea.

## 8. Modelo de negocio

Hoy no hay modelo de ingresos.

- Un usuario, un teléfono, sin cuota.
- No se venden datos. No hay analítica de terceros en el `pubspec`.
- El valor para quien la usa es no depender de un banco ni de una nube, y no perder el hilo entre dinero, citas y notas.
- El costo de operarla, mientras siga offline, es cero de servidor. El costo de perder el teléfono sin respaldo lo pone la persona.

Si se evaluara como producto para muchas personas, el hueco principal es ese: **no hay cuenta ni copia fuera del teléfono**. El respaldo manual es fácil de olvidar. Todo lo demás (registro, privacidad, multi-usuario, precio) habría que construirlo encima. La interfaz y las reglas de dinero sí están y se pueden conservar, sincronizando la misma base local.

## 9. Cómo se siente usarla

Idioma de la interfaz: español, montos al estilo boliviano (coma decimal). Pensada en vertical, botones altos, una sola familia tipográfica. Modo noche con fondo azul muy oscuro y acento cian. Modo día con fondo gris azulado y acento azul. Verde solo para ingresos, rojo solo para gastos, ámbar solo para avisos.

El flujo feliz: crear cuenta, anotar una cuenta de banco o efectivo, registrar gastos e ingresos, mirar el mes en Resumen, poner una cita con alarma, dictar una nota. Exportar un respaldo de vez en cuando.

## 10. Calidad que ya se puede comprobar

- `flutter analyze` del proyecto se ha dejado sin avisos en las últimas pasadas de esta versión.
- Tests automáticos en `test/`: dinero (parseo y conversión), clave de la base, borrado de transferencias y préstamos, interés de préstamos, plan de recordatorios, identificadores de alarma, interés interno de caja de ahorro y filtros de movimientos por nombre, monto y fecha.
- No sustituyen una prueba en el teléfono. Alarmas, huella, micrófono y el aspecto visual dependen del aparato.

## 11. Límites conocidos, para no evaluar de más

- Un solo perfil por instalación. No hay familia ni empresa.
- Sin internet no se pierde función de negocio, y con internet tampoco se gana sincronización.
- Los precios de cripto y el tipo de cambio no se actualizan solos.
- El interés de banco es una simulación contable, no un producto bancario.
- iOS no está preparado.
- Publicar en Play Store no está hecho (`publish_to: 'none'`). Hace falta cuenta de desarrollador y la firma de release, que ya está prevista en el proyecto Android.

## 12. Dónde mirar el código

| Pregunta | Archivo |
|---|---|
| Arranque | `lib/main.dart`, `lib/app/app.dart` |
| Rutas y sesión | `lib/app/router.dart`, `lib/core/providers.dart` |
| Tablas | `lib/core/db/database.dart` |
| Cifrado del archivo | `lib/core/db/open_encrypted_database.dart`, `lib/core/security/db_key_service.dart` |
| Contraseña | `lib/core/security/user_auth_service.dart`, `lib/core/security/crypto_kdf.dart` |
| Dinero | `lib/core/money/money.dart` |
| Interés interno | `lib/core/money/bank_yield.dart`, `lib/features/finanzas/data/bank_yield_service.dart` |
| Respaldo | `lib/core/backup/backup_service.dart` |
| Tema | `lib/app/theme.dart` |
| Dependencias | `pubspec.yaml` |
