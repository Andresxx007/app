# Bitácora — Especificación para Cursor (v1.4 a v2.0)

Documento de trabajo para implementar en Cursor, en orden, partiendo de **Bitácora v1.3.6+19** (esquema de base 5, ver `INFORME_BITACORA.md`). Hecho el 23 de noviembre de 2026.

**Cómo usarlo (3 pasos):**

1. Copia este archivo a tu proyecto como `docs/BITACORA_SPEC.md`.
2. Crea la regla de proyecto de la sección 3 (`.cursor/rules/bitacora.mdc`). Si tu versión de Cursor usa otro formato de reglas, pégala en Settings → Rules.
3. Trabaja **una versión por conversación**, con el prompt de la sección 7. Prueba en tu Poco antes de pasar a la siguiente.

**Lo que no está verificado** (código sin compilar, parsers sin datos reales, tasas bancarias) está marcado con ⚠️. Cursor debe tratar esos puntos como hipótesis y probarlos.

---

## 1. Veredicto sobre las ideas (las tuyas y las de mi investigación)

| Idea | Veredicto | Por qué |
|---|---|---|
| **Cierre del día + «Hoy»** | **Adoptar y subir de prioridad** | Es el hábito que hace volver cada día. Mi investigación proponía una revisión semanal; la diaria es mejor si es corta y opcional. El 22 % que evita mirar sus finanzas (encuesta de EE. UU.) necesita una entrada suave, no un informe largo |
| **Dictar el movimiento por voz** | **Adoptar** | Coincide con mi propuesta de entrada ultrarrápida. Ya existe el dictado de notas |
| **Avisos que unen dinero y agenda** | **Adoptar (prioridad alta)** | Barato, usa lo que ya tienes y es lo que más separa a Bitácora de un calendario común. «Mañana cobras» exige **pagos recurrentes**, que hoy faltan |
| **Resumen en palabras** | **Adoptar** | No necesita IA: son frases armadas con reglas. Barato y se siente distinto |
| **Metas con ritmo («a este ritmo llegas en marzo»)** | **Adoptar** | Usa la compra planificada que ya existe |
| **Recibo por foto sin leer el monto** | **Adoptar, con cuidado** | Guardar la foto basta al principio. Las fotos pesan y son sensibles: hay que comprimirlas, cifrarlas e incluirlas con criterio en el respaldo |
| **Dos tipos de cambio como «el número que importa»** | **Cambiar** | La idea se apoya en que el paralelo se separa del oficial. Desde que el dólar se liberó (fines de junio de 2026) están casi iguales: el BCB publicó Bs 11,75 el 23 de noviembre, y a fines de octubre el paralelo estaba ~Bs 0,10 sobre el oficial. **Corrijo mi propia recomendación anterior** de hacer del cambio dual una prioridad. Lo que ahora importa es que **el cambio se mueve a diario**: el valor del dólar *en la fecha de cada movimiento* y un **libro de dólares** con costo promedio |
| **Sincronización con cuenta propia en línea** | **No ahora; sí el problema que resuelve** | Es el mayor cambio de producto: pasa de «todo en tu teléfono» (tu mejor promesa) a servidor, cuentas, costos y responsabilidad por datos financieros ajenos. El problema real (cambiar de teléfono sin perder todo) se resuelve antes con **respaldo automático cifrado + código de recuperación**. Si algún día lanzas a otras personas, revisa la normativa de datos personales de Bolivia con tus socios abogados (yo no la investigué) |
| **Casa: dinero compartido** | **Posponer, con una alternativa sin servidor** | Necesita sincronizar entre teléfonos. Alternativa que propongo para v2.0: **grupos por archivo** (cada persona exporta un paquete cifrado por WhatsApp y el otro lo importa; la unión es sin conflictos). Es experimental |
| **«No mostrar el cálculo del interés de la caja de ahorro»** | **Rechazar** | Hoy la app inserta ingresos «Interés» con tasas fijas en el código que **no pude verificar**. Un libro que mete dinero sin que el usuario lo vea pierde la confianza. Debe ser opcional por cuenta, con tasa visible y confirmación |
| **No conectar bancos ni tarjetas** | **De acuerdo** | Pero hay un camino intermedio sin API ni permiso del banco: **leer las notificaciones** de tus apps de banco y billetera (con tu permiso, en el teléfono) y proponer el movimiento |
| **No cripto en vivo, ni red social, ni chat** | **De acuerdo** | |
| *Mi idea: captura automática de pagos* | **Adoptar, es la pieza central** | El 57 % de los pagos QR es de menos de Bs 50 y los QR crecieron 119 % en el primer semestre de 2026. A mano no se sostiene |
| *Mi idea: libro de dólares / USDT* | **Adoptar** | Responde al nuevo régimen cambiario |
| *Mi idea: pasanaku personal* | **Condicional** | La práctica existe, pero **no encontré cifras de uso**. Pregunta a 10 conocidos antes de construirlo |
| *Mi idea: espacios (Personal, Pris Studio, Fortis…)* | **Adoptar** | Barato y evita mezclar dinero personal con el de tus marcas |
| *Mi idea: respaldo automático y código de recuperación* | **Adoptar, va primero** | Sin esto, el resto no importa |

**Orden final:** confianza (respaldo, recuperación, interés honesto) → «Hoy» con voz y avisos → captura automática → dólar, metas y recibos → compartir → grupos por archivo (experimental).

---

## 2. Visión y principios

**En una frase:** el cuaderno de dinero y tiempo de una persona en Bolivia, privado en su teléfono, que le dice cada día cómo va en bolivianos de verdad y qué tiene que hacer hoy.

Principios (Cursor debe respetarlos al decidir detalles):

1. **Menos de 5 segundos** para registrar un gasto. Si una función añade pasos, está mal.
2. **El teléfono es la fuente de la verdad.** Sin cuenta ni servidor propio. Todo lo que salga del teléfono es una acción explícita del usuario.
3. **Nunca inventar dinero.** Toda cifra que la app genera por su cuenta (interés, recurrentes, capturas) entra como **propuesta que el usuario confirma**.
4. **Dinero y tiempo juntos.** Cada pantalla de dinero con fecha enlaza a la agenda, y viceversa.
5. **Sin culpa.** Textos neutros, sin rachas, puntos ni reproches.
6. **Bs primero.** Los montos van en bolivianos; el dólar es un saldo y un riesgo que se explica.

---

## 3. Reglas del proyecto para Cursor

Guarda esto como `.cursor/rules/bitacora.mdc` (con `alwaysApply: true`):

```markdown
---
description: Reglas de Bitácora
alwaysApply: true
---
# Bitácora: reglas obligatorias

- App Flutter solo Android, en español de Bolivia (coma decimal, «Bs»). Formato oración, sin mayúsculas sostenidas.
- Dinero SIEMPRE en centavos enteros (`int`). Nunca `double` para saldos o montos. Cambio guardado como entero × 10.000 (6,96 → 69600).
- Los saldos se calculan, no se guardan. No cambies esa lógica.
- Estado con Riverpod 3; rutas con go_router; base con Drift sobre SQLCipher. No agregues otros frameworks de estado.
- Colores y tipografía SOLO desde `lib/app/theme.dart` (`context.tokens`, `Theme.of(context)`). Prohibido `Color(0x…)` o `Colors.xxx` en widgets.
- Toda tabla o columna nueva lleva migración (`schemaVersion` + paso en `onUpgrade`) y una prueba que abra una base del esquema anterior y verifique que no se pierden datos.
- Nada sale del teléfono sin acción explícita del usuario. No agregues analítica, anuncios ni SDK de terceros. No agregues permiso INTERNET sin avisarme.
- Nada que genere dinero solo: lo automático entra como «por confirmar».
- Textos de interfaz: usa los de `docs/BITACORA_SPEC.md` sección 6 cuando existan.
- Zonas táctiles de al menos 44 × 44 px; soporta letra al 130 % sin desbordes; contraste mínimo 4,5:1.
- Antes de dar algo por terminado: `flutter analyze` sin avisos, `flutter test` en verde y los criterios de aceptación de la versión. Si algo no se pudo probar en un teléfono real, dilo; no lo marques como cumplido.
- No toques PIN/contraseña, cifrado ni respaldo salvo que la tarea lo pida.
- Una función por vez. No refactorices archivos que no necesitas.
```

---

## 4. Hoja de ruta

| Versión | Tema | Qué incluye | Esquema |
|---|---|---|---|
| **1.4** | Confianza | Código de recuperación + respaldo automático; interés opcional y transparente; bloqueo configurable; tipo de cambio actualizado y con fecha; exportar CSV | 6 |
| **1.5** | Hoy | Pantalla «Hoy» y cierre del día; dictar movimientos; pagos recurrentes; avisos que unen dinero y agenda; resumen en palabras | 7 |
| **1.6** | Captura | Bandeja «Por confirmar»; lectura de notificaciones de bancos y billeteras | 8 |
| **1.7** | Dinero con sentido | Libro de dólares/USDT; metas con ritmo y «apartar»; recibo por foto; espacios | 9 |
| **1.8** | Compartir | Cobrar y dividir por WhatsApp; pasanaku (solo si lo validaste) | 10 |
| **2.0** | Experimental | Grupos por archivo (casa/pareja sin servidor) | 11 |
| **1.11** | Libreta | Listas de compra + fiados (gasto al fiar) | 12 |
| **1.12** | Garaje (1) | Vehículos, combustible (gasolina/diésel/GNV), consumo | 13 |
| **1.13** | Garaje (2) | Mantenimiento y documentos con avisos | 14 |

«Completa» es relativo: ninguna app lo está nunca. Mi definición de **«lista para usar a diario»** es haber cerrado de la 1.4 a la 1.7.

Mapa de archivos nuevos (sobre la estructura actual de `lib/`):

```
lib/core/backup/recovery_code.dart, backup_scheduler.dart
lib/core/money/quick_entry_parser.dart, fx_lots.dart, goal_projection.dart, daily_allowance.dart
lib/core/notifications/money_reminders.dart
lib/core/capture/capture_queue.dart, payment_extractor.dart, capture_ingest_service.dart
android/app/src/main/kotlin/.../BitacoraNotificationListener.kt
lib/features/hoy/ (pantalla «Hoy», cierre del día, narrador)
lib/features/finanzas/por_confirmar/, recurrentes/, dolares/, espacios/, recibos/
```

---

## 5. Especificación por versión

### 5.1 Versión 1.4 — Confianza (esquema 6)

**Objetivo:** que nadie pierda sus datos y que ninguna cifra aparezca sin que el usuario la vea.

**A. Código de recuperación y respaldo automático** (unificados)

- Al crear la cuenta (y desde Mi cuenta → Respaldo para quien ya tiene), la app genera un **código de recuperación** de 24 caracteres. Se muestra una sola vez, con botón «Ya lo anoté» (exige confirmar escribiendo los últimos 4 caracteres). Ese código es la **contraseña del respaldo**.
- El código se guarda en el Keystore para poder respaldar solo; el usuario puede verlo de nuevo pidiendo su contraseña.
- **Respaldo automático:** al abrir la app (o volver a primer plano), si pasaron más de 7 días desde el último respaldo, se crea un archivo cifrado con el código y se guarda en la carpeta elegida por el usuario. No se usa un trabajo en segundo plano como método principal porque en Xiaomi no es confiable.
- Si no hay carpeta configurada o falla, se muestra una franja en Resumen: «Hace N días que no respaldas» con botón «Respaldar ahora» (menú de compartir del teléfono).
- Más de 14 días sin respaldo: la franja pasa a color de aviso.
- Se conservan los últimos 5 respaldos.
- Botón «Probar restauración»: descifra el último respaldo, abre una copia temporal, comprueba que el esquema sea compatible y cuenta filas; **no reemplaza** la base.
- ⚠️ **Carpeta automática en Android:** con almacenamiento por ámbitos (SAF) hace falta un permiso persistente de carpeta, que depende de un paquete. Cursor debe elegir un paquete mantenido, probarlo en el Poco y, si no hay uno fiable, dejar solo el flujo «Respaldar ahora» con recordatorio.
- ⚠️ **Instalación nueva:** verifica el flujo completo «teléfono nuevo → instalar → restaurar con archivo y código → ¿cómo entro?». Hoy el informe no aclara dónde vive el usuario y su contraseña tras restaurar. Debe quedar resuelto y con prueba.

```dart
// lib/core/backup/recovery_code.dart
import 'dart:math';

/// 24 caracteres de un alfabeto de 32 (sin 0, O, 1, I): 120 bits.
String generateRecoveryCode() {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  final raw = List.generate(24, (_) => alphabet[r.nextInt(alphabet.length)]).join();
  return [for (var i = 0; i < raw.length; i += 4) raw.substring(i, i + 4)].join('-');
}

/// Para comparar y derivar la clave: sin guiones, espacios ni minúsculas.
String normalizeRecoveryCode(String input) =>
    input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
```

**B. Interés opcional y transparente**

- Nuevas columnas en `Accounts`: `yieldEnabled` (bool, por defecto **false**), `yieldRateBps` (int, nulo), `yieldTaxBps` (int, por defecto 0).
- Las cuentas que hoy ya generan interés quedan con `yieldEnabled = true` y se les muestra un aviso único: «Bitácora calcula interés en esta cuenta con estas tasas. Revísalas con tu banco».
- Los valores actuales del código (2 %, 1,25 %, 0,10 %, 13 %) pasan a ser **valores de referencia editables**, etiquetados «Sin verificar».
- Al cerrar el mes, el interés **no se inserta solo**: se crea una propuesta (más adelante, en la bandeja «Por confirmar» de la 1.6; mientras tanto, una tarjeta en el detalle de la cuenta con botones «Registrar» y «Ignorar»).
- El detalle de la cuenta muestra la fórmula y las tasas usadas.

**C. Bloqueo configurable:** opciones «Al instante / 1 minuto / 5 minutos» (por defecto 1 minuto) en Privacidad. Hoy es fijo en 30 s y choca con el flujo de pagar en la app del banco y volver.

**D. Tipo de cambio**

- Reemplaza los valores de ejemplo: ninguno por defecto; el primer uso pide un valor. Referencia: el BCB publicó Bs 11,75 el 23 de noviembre de 2026.
- Cada tipo de cambio guardado lleva fecha y una etiqueta de origen (oficial, paralelo u otro). La interfaz muestra **uno** como principal y el segundo es opcional.
- Si hay saldos en USD y el último cambio guardado tiene más de 3 días, Resumen muestra «Tu tipo de cambio es de hace N días. Actualízalo» (el cambio se mueve a diario).
- Patrimonio en las dos referencias solo si existen ambas y difieren más de 2 %.
- *Opcional, decisión tuya:* un botón «Traer el oficial del BCB» que hace **una** consulta a la página pública del BCB. Requiere permiso INTERNET (hoy la app no tiene tráfico de red propio), y la página puede cambiar su formato. Si no lo quieres, deja solo la entrada manual.

**E. Exportar:** CSV de movimientos con filtros de fecha y cuenta (separador `;`, coma decimal, codificación UTF-8 con BOM para que Excel lo abra bien). PDF queda para después.

**Criterios de aceptación 1.4**

- [ ] Nueva cuenta: se muestra el código una sola vez y no se puede avanzar sin confirmarlo.
- [ ] Con carpeta configurada, abrir la app con respaldo de más de 7 días crea un archivo nuevo y borra los más antiguos (quedan 5).
- [ ] «Probar restauración» reporta éxito sin tocar la base actual.
- [ ] Restaurar en un teléfono limpio con archivo + código deja la app usable y se puede entrar.
- [ ] Ninguna cuenta nueva genera interés sin activarlo; las existentes muestran el aviso y las tasas.
- [ ] Ningún ingreso «Interés» se inserta sin confirmación.
- [ ] El bloqueo respeta la opción elegida.
- [ ] Prueba de migración 5 → 6 en verde.

---

### 5.2 Versión 1.5 — Hoy (esquema 7)

**Objetivo:** que la persona abra la app cada día porque le dice cómo va y qué toca hacer.

**A. Pantalla «Hoy»**

Va como tarjeta superior en Resumen y como pantalla completa al tocarla. Contenido, en este orden (se omite lo que está vacío):

```
┌ Hoy · martes 24 de noviembre ─────────────┐
│ ⚑ 3 pagos por confirmar            (1.6)  │
│ Agenda                                     │
│   15:30  Reunión con el presidente  🔔     │
│ Dinero que vence                           │
│   Hoy     Cobrar a María      Bs 500       │
│   Mañana  Pagar internet      Bs 180       │
│ Presupuesto de noviembre                   │
│   ▓▓▓▓▓▓▓░░░  Bs 2.480 de 3.200            │
│   «Te quedan 6 días y Bs 720.»             │
│ Hoy puedes gastar  Bs 120      (si hay presupuesto)
└────────────────────────────────────────────┘
```

**B. Cierre del día** (opcional, preguntado en la primera semana; hora elegible, por defecto 20:30)

Notificación: «¿Cerramos el día? Anotaste 4 movimientos.» Abre una pantalla con: lo gastado y cobrado hoy, lo que vence mañana, lo pendiente de confirmar y el resumen en palabras. Máximo **una** notificación de cierre por día y **máximo 3 notificaciones de dinero por día** en total (para no cansar).

**C. Dictar movimientos**

Botón de micrófono en el encabezado de Resumen y en el formulario de movimiento. Flujo: hablas → aparece una **tarjeta de confirmación** con monto, tipo, concepto, cuenta y fecha, que se puede editar → «Guardar». Nunca se guarda sin ver la tarjeta. Usa `speech_to_text` con el idioma del teléfono (`es_BO`, y si no existe, `es_ES` o `es_MX`).

⚠️ Analizador de reglas en español (no es IA), sin internet. Este código es un **punto de partida sin compilar**: Cursor debe completarlo, probarlo con el archivo de casos y ajustar:

```dart
// lib/core/money/quick_entry_parser.dart
enum EntryKind { expense, income, loanLent, loanBorrowed }

class ParsedEntry {
  const ParsedEntry({
    required this.kind,
    this.amountCents,
    this.currency = 'BOB',
    this.rateE4,
    this.what,
    this.person,
    this.accountHint,
    this.daysAgo = 0,
  });
  final EntryKind kind;
  final int? amountCents;
  final String currency;
  final int? rateE4;      // solo si se dijo «a 11,80» con dólares
  final String? what;     // «mercado», «almuerzo»…
  final String? person;   // préstamos
  final String? accountHint; // «efectivo», «qr», «banco»
  final int daysAgo;
  bool get isComplete => (amountCents ?? 0) > 0;
}

class QuickEntryParser {
  static String _plain(String s) => s
      .toLowerCase()
      .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
      .replaceAll('ó', 'o').replaceAll('ú', 'u').replaceAll('ñ', 'n')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// «1.500,50» → 150050 · «20,5» → 2050 · «20» → 2000
  static int? _toCents(String raw) {
    var s = raw.trim();
    if (RegExp(r'^\d{1,3}(\.\d{3})+(,\d{1,2})?$').hasMatch(s)) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '.');
    }
    final v = double.tryParse(s);
    return v == null ? null : (v * 100).round();
  }

  static ParsedEntry parse(String input) {
    final t = _plain(input);

    final isUsd = RegExp(r'\b(dolar(es)?|usd|\$us|us\$)\b').hasMatch(t);
    final currency = isUsd ? 'USD' : 'BOB';

    // Tipo de cambio dicho: «a 11,80», solo si hay dólares
    int? rateE4;
    var rest = t;
    if (isUsd) {
      final m = RegExp(r'\b(?:a|cambio)\s+(\d{1,2}(?:[.,]\d{1,2})?)\b').firstMatch(t);
      if (m != null) {
        final cents = _toCents(m.group(1)!);
        if (cents != null) rateE4 = cents * 100; // «11,80» → 1180 centavos → 118000 (×10.000)
        rest = t.replaceFirst(m.group(0)!, ' ');
      }
    }
    // NOTA para Cursor: cubrir con prueba que «a 11,80» dé rateE4 == 118000.

    final amountMatch =
        RegExp(r'(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)').firstMatch(rest);
    final amount = amountMatch == null ? null : _toCents(amountMatch.group(1)!);

    // Tipo
    EntryKind kind = EntryKind.expense;
    String? person;
    final lent = RegExp(r'\bpreste a (\w+)').firstMatch(t);
    final borrowed = RegExp(r'\bme prest(?:o|aron)\s*(?:a\s+)?(\w+)?').firstMatch(t);
    if (lent != null) {
      kind = EntryKind.loanLent;
      person = lent.group(1);
    } else if (borrowed != null && RegExp(r'\bme prest').hasMatch(t)) {
      kind = EntryKind.loanBorrowed;
      person = borrowed.group(1);
    } else if (RegExp(r'\b(cobre|gane|me pagaron|me depositaron|recibi|vendi|ingreso)\b')
        .hasMatch(t)) {
      kind = EntryKind.income;
    }

    // Concepto: lo que sigue a «en», «de» o «para», sin artículos
    String? what;
    final w = RegExp(r'\b(?:en|de|para)\s+(?:(?:el|la|los|las|un|una)\s+)?([a-z ]{2,30}?)(?=\s+(?:con|por|ayer|hoy|a las)\b|$)')
        .firstMatch(rest);
    if (w != null) what = w.group(1)?.trim();

    final acc = RegExp(r'\bcon\s+(efectivo|qr|banco|tarjeta|billetera|\w+)').firstMatch(t);
    final daysAgo = t.contains('anteayer') ? 2 : (t.contains('ayer') ? 1 : 0);

    return ParsedEntry(
      kind: kind,
      amountCents: amount,
      currency: currency,
      rateE4: rateE4,
      what: what,
      person: person,
      accountHint: acc?.group(1),
      daysAgo: daysAgo,
    );
  }
}
```

Casos que Cursor debe cubrir con pruebas (archivo `test/quick_entry_parser_test.dart`):

| Se dice | Resultado esperado |
|---|---|
| «gasté 20 en el mercado» | gasto, 2.000, BOB, concepto «mercado» |
| «gasté 35,50 en almuerzo con efectivo» | gasto, 3.550, concepto «almuerzo», cuenta «efectivo» |
| «cobré 200 de Carlos» | ingreso, 20.000, concepto «carlos» |
| «presté 300 a María» | préstamo prestado, 30.000, persona «maria» |
| «me prestó Juan 500» | préstamo recibido, 50.000, persona «juan» |
| «compré 50 dólares a 11,80» | gasto en USD, 5.000, cambio 118.000 |
| «gasté 1.500 en el alquiler ayer» | gasto, 150.000, concepto «alquiler», 1 día atrás |
| «hola» | sin monto → pide corregir, no guarda |

**D. Pagos recurrentes** (alquiler, sueldo, internet, cuotas, suscripciones)

Nueva tabla `RecurringRules` (ver sección 5.5 de datos). Reglas:

- Frecuencia: semanal, quincenal o mensual (con día del mes; si el mes no tiene ese día, usa el último).
- Al llegar la fecha **no se crea el movimiento solo**: aparece «¿Ya pagaste el internet? Bs 180» con «Sí, registrar», «Cambiar monto» y «Omitir este mes».
- Si el usuario no responde, la regla sigue pendiente (no se pierde) y se muestra en «Hoy».
- Se pueden pausar y terminar.
- Los ingresos recurrentes (sueldo) alimentan «mañana cobras».

**E. Avisos que unen dinero y agenda** (`lib/core/notifications/money_reminders.dart`)

| Aviso | Cuándo | Texto de ejemplo |
|---|---|---|
| Cobro que vence | 1 día antes y el mismo día | «María te debe Bs 500 y vence mañana» |
| Pago que vence | 1 día antes | «Mañana vence tu préstamo con Pedro: Bs 1.000» |
| Recurrente | el día anterior | «Mañana vence el internet: Bs 180» |
| Ingreso esperado | el día anterior | «Mañana cobras tu sueldo: Bs 4.800» |
| Presupuesto | al pasar 80 % y 100 % de una categoría, al guardar un gasto | «Ya usaste el 80 % de Comida este mes. Quedan Bs 340» |
| Tipo de cambio viejo | si hay USD y pasan 3 días | «Actualiza tu tipo de cambio» |

Reglas: cada aviso se programa una sola vez (clave única), se cancela si la deuda se paga o la regla cambia, se agrupa en un canal «Dinero» que el usuario puede silenciar, **máximo 3 por día**, y se vuelven a programar al abrir la app (red de seguridad en Xiaomi). Lo importante usa el mismo mecanismo de alarma de la agenda si el usuario lo marca como importante.

**F. Resumen en palabras** (`lib/features/hoy/narrator.dart`): frases armadas con reglas y datos reales. Plantillas en la sección 6. Máximo 3 frases, sin adornos, sin juicios. Nunca se muestra una frase si el dato que la sustenta no existe.

**G. «Hoy puedes gastar»** (solo si hay un presupuesto total del mes):

```dart
// lib/core/money/daily_allowance.dart
int dailyAllowanceCents({
  required int monthlyBudgetCents,
  required int spentThisMonthCents,
  required int pendingFixedCents,   // recurrentes y cuotas que faltan este mes
  required int reservedForGoalsCents,
  required int daysLeftInclToday,
}) {
  final free = monthlyBudgetCents - spentThisMonthCents - pendingFixedCents - reservedForGoalsCents;
  if (free <= 0 || daysLeftInclToday <= 0) return 0;
  return free ~/ daysLeftInclToday;
}
```

**Criterios de aceptación 1.5**

- [ ] «Hoy» muestra solo secciones con contenido y se abre en menos de 1 segundo con 5.000 movimientos.
- [ ] Dictar «gasté 20 en el mercado» abre una tarjeta de confirmación correcta; nada se guarda sin tocar «Guardar».
- [ ] Los 8 casos de la tabla pasan en pruebas.
- [ ] Un recurrente mensual del día 31 cae el 30 en abril y el 28 o 29 en febrero.
- [ ] Un préstamo pagado cancela sus avisos pendientes.
- [ ] Nunca llegan más de 3 notificaciones de dinero en un día.
- [ ] Las alarmas importantes de la agenda siguen sonando con el teléfono bloqueado (prueba manual en el Poco, incluida una noche).
- [ ] Prueba de migración 6 → 7 en verde.

---

### 5.3 Versión 1.6 — Captura automática (esquema 8)

**Objetivo:** que los pagos QR y las transferencias se propongan solos, para confirmarlos con un toque.

**Cómo funciona**

1. En Mi cuenta → «Captura automática», el usuario activa el permiso especial «Acceso a notificaciones» de Android.
2. La app **solo lee** las notificaciones de las apps que el usuario marque. Para elegirlas, muestra la lista de apps que **ya publicaron notificaciones desde que activó la función** (solo se registran nombres de paquete; no se usa permiso para listar todas las apps).
3. Un servicio nativo (Kotlin) recibe cada notificación de una app elegida y guarda en una **cola cifrada** (clave del Keystore) solo: paquete, título, texto y hora. Se borra al ingerirla y, en todo caso, a los 7 días.
4. Al abrir la app, o cuando esté abierta, Dart toma la cola, extrae monto, moneda, dirección (pagaste/recibiste) y contraparte, y crea filas en `PendingEntries` con `dedupeKey` único (para no duplicar).
5. La bandeja «Por confirmar» (tarjeta en Hoy y pantalla propia) muestra cada propuesta con «Aceptar», «Editar» y «Descartar». Al aceptar, se crea el movimiento. La app aprende `MerchantRules` (comercio → categoría y cuenta) para la siguiente vez.
6. No se guarda el texto original de la notificación en la base.

⚠️ **Lo que puede salir mal (Cursor debe tratar esto como riesgo, no como detalle):**

- Los mensajes de cada banco y billetera son distintos y cambian. **No inventes formatos.** Crea `test/fixtures/notifications/` con ejemplos reales **anonimizados** que yo aporte (idealmente 20 por app), y escribe los extractores guiados por esos ejemplos. Hasta tenerlos, usa solo el extractor genérico de abajo y márcalo como «experimental».
- Algunos pagos QR no traen el comercio. En ese caso la propuesta queda sin concepto y el usuario lo escribe.
- En Xiaomi el servicio debe sobrevivir: agrega «Captura activa» a la pantalla de salud de alarmas y avisa si el servicio está apagado.
- Si algún día publicas en Play Store, revisa sus políticas sobre acceso a notificaciones (no lo verifiqué).
- Necesita código nativo de Android. Cursor debe hacerlo con cuidado, sin tocar el resto del manifiesto.

```dart
// lib/core/capture/payment_extractor.dart  (genérico y experimental)
class CapturedPayment {
  const CapturedPayment({
    required this.amountCents,
    required this.currency,
    required this.isIncoming,
    this.counterparty,
  });
  final int amountCents;
  final String currency;     // 'BOB' | 'USD'
  final bool isIncoming;
  final String? counterparty;
}

class GenericPaymentExtractor {
  static final _amountBefore =
      RegExp(r'(?:bs\.?|bob|usd|\$us|us\$)\s*(\d[\d.,]*)', caseSensitive: false);
  static final _amountAfter =
      RegExp(r'(\d[\d.,]*)\s*(?:bs\b|bob\b|usd\b|dolares)', caseSensitive: false);
  static final _out = RegExp(
      r'\b(pagaste|pago realizado|compra|enviaste|transferiste|debito|retiro)\b',
      caseSensitive: false);
  static final _in = RegExp(
      r'\b(recibiste|abono|deposito|te enviaron|te transfirieron|credito)\b',
      caseSensitive: false);

  /// Devuelve null si no hay certeza razonable: preferible no proponer a proponer mal.
  static CapturedPayment? extract(String title, String body) {
    final text = '$title $body';
    final m = _amountBefore.firstMatch(text) ?? _amountAfter.firstMatch(text);
    if (m == null) return null;
    final amount = _toCents(m.group(1)!);
    if (amount == null || amount <= 0) return null;
    final incoming = _in.hasMatch(text);
    final outgoing = _out.hasMatch(text);
    if (incoming == outgoing) return null; // ambiguo o sin dirección
    final usd = RegExp(r'usd|\$us|us\$|dolar', caseSensitive: false).hasMatch(text);
    return CapturedPayment(
      amountCents: amount,
      currency: usd ? 'USD' : 'BOB',
      isIncoming: incoming,
    );
  }

  static int? _toCents(String raw) {
    var s = raw.replaceAll(RegExp(r'[.,]$'), '');
    if (RegExp(r'^\d{1,3}(\.\d{3})+(,\d{1,2})?$').hasMatch(s)) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '.');
    }
    final v = double.tryParse(s);
    return v == null ? null : (v * 100).round();
  }
}
```

**Criterios de aceptación 1.6**

- [ ] Sin el permiso activado no se lee ninguna notificación.
- [ ] Solo se procesan las apps marcadas por el usuario.
- [ ] Una notificación duplicada no crea dos propuestas.
- [ ] El texto original no queda en la base ni en el respaldo; la cola se vacía tras ingerir.
- [ ] Una propuesta ambigua (sin dirección o sin monto) **no** se crea.
- [ ] Aceptar crea el movimiento en la cuenta correcta y el comercio aprendido se aplica la siguiente vez.
- [ ] Desactivar la función borra la cola y la lista de apps elegidas.
- [ ] Con las notificaciones reales de mis apps (fixtures), el extractor acierta monto y dirección en al menos el 90 % (si no llega, queda «experimental» y se dice).
- [ ] Prueba de migración 7 → 8 en verde.

---

### 5.4 Versión 1.7 — Dinero con sentido (esquema 9)

**A. Libro de dólares y USDT** (sección «Dólares» en Inversiones o en Cuentas)

- Cada compra de USD o USDT es un **lote** con fecha y cambio (el cambio de ese día, no el de hoy).
- Cada venta o gasto en dólares consume lotes por **orden de llegada (FIFO)** y registra ganancia o pérdida realizada en Bs.
- Pantalla: dólares en el libro, **costo promedio**, **valor hoy** (con tu tipo de cambio guardado) y **ganancia cambiaria no realizada**. Una frase: «Tus USD 320 te costaron Bs 3.150. Hoy valen Bs 3.760: +Bs 610 por el cambio.»
- Regla clave: separa «lo que ahorraste» de «lo que cambió el dólar» en reportes y en el patrimonio.
- Los lotes se pueden crear a mano o desde un movimiento de compra de dólares.

```dart
// lib/core/money/fx_lots.dart
import 'dart:math';

class Lot {
  Lot(this.id, this.date, this.rateE4, this.remainingCents);
  final int id;
  final DateTime date;
  final int rateE4;          // Bs por USD × 10.000
  int remainingCents;        // USD en centavos que aún quedan del lote
}

class Disposal {
  const Disposal(this.proceedsBobCents, this.costBobCents, this.used);
  final int proceedsBobCents;
  final int costBobCents;
  final List<(int lotId, int usedCents)> used;
  int get gainBobCents => proceedsBobCents - costBobCents;
}

/// Vende USD usando lotes FIFO. Lanza StateError si no alcanza.
Disposal disposeFifo(List<Lot> lots, int sellUsdCents, int sellRateE4) {
  var left = sellUsdCents;
  var cost = 0;
  final used = <(int, int)>[];
  final ordered = lots.where((l) => l.remainingCents > 0).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  for (final lot in ordered) {
    if (left == 0) break;
    final take = min(left, lot.remainingCents);
    cost += (take * lot.rateE4 / 10000).round();
    lot.remainingCents -= take;
    left -= take;
    used.add((lot.id, take));
  }
  if (left > 0) throw StateError('No hay suficientes dólares en el libro');
  final proceeds = (sellUsdCents * sellRateE4 / 10000).round();
  return Disposal(proceeds, cost, used);
}

/// Cambio promedio ponderado de lo que queda (×10.000). 0 si no hay saldo.
int averageRateE4(List<Lot> lots) {
  var qty = 0;
  var weighted = 0;
  for (final l in lots) {
    qty += l.remainingCents;
    weighted += l.remainingCents * l.rateE4;
  }
  return qty == 0 ? 0 : (weighted / qty).round();
}

/// Ganancia no realizada en Bs (centavos) con el cambio actual.
int unrealizedGainBobCents(List<Lot> lots, int currentRateE4) => lots.fold<int>(
    0, (s, l) => s + (l.remainingCents * (currentRateE4 - l.rateE4) / 10000).round());
```

Pruebas mínimas: una venta que consume dos lotes; venta mayor al saldo (error); promedio con un solo lote; ganancia negativa si el cambio bajó; redondeo en montos pequeños.

**B. Metas con ritmo y «apartar»** (sobre `PlannedPurchases`)

- Cada aporte a una meta queda en `GoalContributions` con fecha.
- La proyección usa el ritmo de los últimos 90 días (o desde el primer aporte si es más reciente, con mínimo 7 días):

```dart
// lib/core/money/goal_projection.dart
DateTime? projectGoalDate({
  required int targetCents,
  required int savedCents,
  required List<(DateTime date, int cents)> contributions,
  required DateTime now,
}) {
  final remaining = targetCents - savedCents;
  if (remaining <= 0) return now;
  if (contributions.isEmpty) return null;
  final first = contributions.map((c) => c.$1).reduce((a, b) => a.isBefore(b) ? a : b);
  final windowDays = (now.difference(first).inDays).clamp(7, 90);
  final since = now.subtract(Duration(days: windowDays));
  final total = contributions.where((c) => c.$1.isAfter(since)).fold<int>(0, (s, c) => s + c.$2);
  if (total <= 0) return null;
  final perDay = total / windowDays;
  return now.add(Duration(days: (remaining / perDay).ceil()));
}
```

- Texto: «A este ritmo llegas en marzo.» Si la proyección pasa de 5 años: «Con este ritmo tardarías más de 5 años. Prueba subir el aporte.» Si no hay aportes: sin frase.
- **Apartar:** la meta puede marcarse «apartada». Es una reserva **virtual**: no mueve dinero ni crea movimientos; solo se resta del «Hoy puedes gastar» y del «disponible». Debe quedar claro en pantalla: «Apartar no mueve tu dinero».

**C. Recibo por foto**

- En el formulario de movimiento y en el detalle: «Agregar recibo» (cámara o galería).
- Se reduce a máximo 1.280 px de lado mayor, JPEG de calidad 70 (≈ 100–250 KB), y se guarda **cifrado** en la carpeta privada de la app (clave del Keystore). Se guarda miniatura.
- Se ve en el detalle del movimiento, con «Compartir» y «Eliminar».
- Al borrar el movimiento se borran sus fotos.
- **Respaldo:** por defecto **sin** fotos (pesan); opción «Incluir recibos» con aviso del tamaño estimado.
- Sin lectura de texto en esta versión.

**D. Espacios**

- `Spaces` (Personal por defecto, y los que el usuario cree: por ejemplo «Pris Studio», «Fortis»). `Transactions.spaceId` opcional.
- Selector en el formulario; filtro en listas y reportes; Resumen puede mostrar «Todo» o un espacio.
- Las cuentas siguen siendo únicas: el espacio es una etiqueta, no una separación de dinero.

**Criterios de aceptación 1.7**

- [ ] Libro: las pruebas FIFO pasan y el saldo de USD del libro coincide con el de las cuentas en dólares (o muestra la diferencia explícitamente).
- [ ] La frase de ganancia cambiaria coincide con un cálculo manual en 3 casos.
- [ ] La proyección de una meta coincide con un cálculo manual; sin aportes no muestra frase.
- [ ] «Apartar» no genera ningún movimiento ni cambia ningún saldo de cuenta.
- [ ] Una foto de 4 MB queda en menos de 400 KB, y no se puede abrir desde la galería del teléfono.
- [ ] El respaldo sin recibos no incluye imágenes; con recibos las restaura.
- [ ] Reportes por espacio suman exactamente el total (sin movimientos sin espacio perdidos).
- [ ] Prueba de migración 8 → 9 en verde.

---

### 5.5 Datos nuevos (resumen para las migraciones)

```dart
// Nuevas tablas (esquema 6 a 9). Ajusta nombres a tu convención actual.
class Spaces extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  IntColumn get colorValue => integer().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get kind => text()();                 // expense | income
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  IntColumn get amount => integer()();
  TextColumn get frequency => text()();            // weekly | biweekly | monthly
  IntColumn get dayOfMonth => integer().nullable()();
  IntColumn get weekday => integer().nullable()(); // 1..7
  DateTimeColumn get nextDue => dateTime()();
  DateTimeColumn get endDate => dateTime().nullable()();
  BoolColumn get remind => boolean().withDefault(const Constant(true))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  IntColumn get spaceId => integer().nullable().references(Spaces, #id)();
}

class PendingEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get source => text()();               // notification | recurring | interest | voice
  TextColumn get kind => text()();                 // expense | income
  IntColumn get amount => integer()();
  TextColumn get currency => text()();
  TextColumn get counterparty => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
  IntColumn get accountId => integer().nullable().references(Accounts, #id)();
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  IntColumn get recurringId => integer().nullable().references(RecurringRules, #id)();
  TextColumn get dedupeKey => text().unique()();
  TextColumn get status => text().withDefault(const Constant('pending'))(); // pending | accepted | dismissed
  DateTimeColumn get createdAt => dateTime()();
}

class MerchantRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get normalizedName => text().unique()();
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  IntColumn get accountId => integer().nullable().references(Accounts, #id)();
  IntColumn get hits => integer().withDefault(const Constant(1))();
}

class Attachments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get transactionId => integer().references(Transactions, #id, onDelete: KeyAction.cascade)();
  TextColumn get relativePath => text()();
  IntColumn get bytes => integer()();
  DateTimeColumn get createdAt => dateTime()();
}

class FxLots extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get asset => text()();                // USD | USDT
  DateTimeColumn get date => dateTime()();
  IntColumn get qtyCents => integer()();
  IntColumn get remainingCents => integer()();
  IntColumn get rateE4 => integer()();
  IntColumn get accountId => integer().nullable().references(Accounts, #id)();
  TextColumn get note => text().nullable()();
}

class FxDisposals extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get lotId => integer().references(FxLots, #id)();
  DateTimeColumn get date => dateTime()();
  IntColumn get qtyCents => integer()();
  IntColumn get sellRateE4 => integer()();
  IntColumn get costBobCents => integer()();
  IntColumn get proceedsBobCents => integer()();
}

class GoalContributions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get purchaseId => integer().references(PlannedPurchases, #id, onDelete: KeyAction.cascade)();
  IntColumn get amount => integer()();
  DateTimeColumn get date => dateTime()();
}

// Columnas nuevas en tablas existentes:
// Accounts:         yieldEnabled (bool, false), yieldRateBps (int?), yieldTaxBps (int, 0)
// Transactions:     spaceId (int?)
// PlannedPurchases: reserved (bool, false)
// ExchangeRates:    sourceLabel (text, 'oficial' | 'paralelo' | 'otro'), si no existe
```

Patrón de migración (un bloque por versión; **nunca borres ni reescribas uno anterior**):

```dart
@override
MigrationStrategy get migration => MigrationStrategy(
  onCreate: (m) async { await m.createAll(); /* seed existente */ },
  onUpgrade: (m, from, to) async {
    // ... pasos existentes hasta la versión 5 ...
    if (from < 6) {
      await m.addColumn(accounts, accounts.yieldEnabled);
      await m.addColumn(accounts, accounts.yieldRateBps);
      await m.addColumn(accounts, accounts.yieldTaxBps);
      // cuentas que hoy ya generan interés: yieldEnabled = true
      await customStatement(
          "UPDATE accounts SET yield_enabled = 1 WHERE type = 'bank'");
    }
    if (from < 7) {
      await m.createTable(spaces);
      await m.createTable(recurringRules);
      await m.addColumn(transactions, transactions.spaceId);
    }
    if (from < 8) {
      await m.createTable(pendingEntries);
      await m.createTable(merchantRules);
    }
    if (from < 9) {
      await m.createTable(attachments);
      await m.createTable(fxLots);
      await m.createTable(fxDisposals);
      await m.createTable(goalContributions);
      await m.addColumn(plannedPurchases, plannedPurchases.reserved);
    }
  },
);
```

⚠️ Los nombres de columnas SQL dependen de la convención de Drift (snake_case por defecto); Cursor debe verificarlos con el esquema real antes de usar `customStatement`.

---

### 5.6 Versión 1.8 — Compartir (esquema 10)

**A. Cobrar por WhatsApp.** En un préstamo vencido o por vencer: botón «Recordar por WhatsApp». Arma el mensaje y abre el menú de compartir del teléfono (sin API de WhatsApp). Mensaje editable. Texto en sección 6.

**B. Dividir una cuenta.** Al registrar un gasto: «Dividir con…» (nombres escritos o contactos tipeados, sin leer la agenda del teléfono). Reparto igual o por montos. Tu parte queda como gasto; lo que te deben los demás queda como **préstamos prestados** ya existentes, ligados a ese gasto. Mensaje por WhatsApp con el detalle.

**C. Pasanaku personal — solo si lo validaste.** Condición: al menos 5 de 10 personas encuestadas participan o han participado en uno.

- `PasanakuGroups`: nombre, moneda, cuota, frecuencia, fecha de inicio, número de participantes, mi turno.
- `PasanakuRounds`: grupo, número de ronda, fecha, quién cobra, si pagué y cuándo.
- La app calcula **cuándo me toca cobrar** y cuánto cobraré (cuota × participantes), avisa antes de cada cuota y de mi cobro, y puede mandar el recordatorio por WhatsApp.
- **No mueve dinero ni garantiza nada:** es un cuaderno. El texto lo dice.
- Cada pago o cobro puede crear el movimiento correspondiente al confirmarlo.

**Criterios de aceptación 1.8**

- [ ] El mensaje de cobro se abre en el menú de compartir con el texto correcto y sin enviarse solo.
- [ ] Dividir 100 entre 3 reparte 33,34 / 33,33 / 33,33 (el centavo sobrante no se pierde).
- [ ] Los préstamos creados al dividir se ven en Préstamos y se cierran al cobrarlos.
- [ ] (Pasanaku) Con 8 participantes, mi turno 3 y cuota semanal de 100, la app muestra el cobro de 800 en la fecha correcta de la ronda 3.
- [ ] Prueba de migración 9 → 10 en verde.

---

### 5.7 Versión 2.0 — Grupos por archivo (experimental, esquema 11)

**Problema:** pareja, cuarto o familia comparten gastos; sincronizar en tiempo real exige servidor.

**Idea:** cada grupo es un **registro de eventos que solo crece** (cada gasto, edición y borrado es un evento con un identificador único `uuid`, la persona que lo creó y la hora). Cada integrante exporta un **paquete cifrado** con los eventos nuevos y se lo manda por WhatsApp; el otro lo importa y la app **fusiona sin duplicar** (los eventos ya vistos se ignoran). Como nada se sobrescribe, no hay conflictos.

- Clave del grupo compartida por código al crear (se pasa en persona o por un canal aparte).
- Las cuentas y movimientos privados nunca entran al grupo; el integrante elige qué gastos publicar.
- Resumen del grupo: quién puso cuánto y quién le debe a quién.
- Límite honesto: **no es en tiempo real**; depende de que se intercambien paquetes.

⚠️ Es la pieza más incierta del plan. No la construyas sin probar antes, con 2 parejas o amigos, si el intercambio por archivo les resulta tolerable. Si no, la alternativa es una sincronización con servidor, que cambia el modelo de negocio y de responsabilidad (revísalo con tus socios abogados).

---

## 6. Textos listos para pegar

**Franjas y avisos**

| Dónde | Texto |
|---|---|
| Respaldo pendiente | Hace {n} días que no respaldas. [Respaldar ahora] |
| Código de recuperación | Anota este código en papel. Sin él no podrás restaurar tus datos en otro teléfono. |
| Confirmar código | Escribe los últimos 4 caracteres para confirmar que lo anotaste. |
| Interés, aviso único | Bitácora calcula interés en esta cuenta con estas tasas. Revísalas con tu banco. |
| Tasas de referencia | Valores de referencia, sin verificar |
| Cambio desactualizado | Tu tipo de cambio es de hace {n} días. Actualízalo. |
| Vacío en «Por confirmar» | No hay pagos por confirmar. |
| Vacío en «Hoy» | No tienes nada pendiente para hoy. |
| Apartar | Apartar no mueve tu dinero: solo lo descuenta de lo que puedes gastar. |
| Pasanaku | Este cuaderno no mueve dinero ni garantiza que los demás paguen. |
| Captura, primera vez | Bitácora leerá solo las notificaciones de las apps que elijas, en tu teléfono. No guarda el texto original. |
| Dictado, error | No entendí el monto. Dilo de nuevo o escríbelo. |

**Notificaciones**

| Aviso | Texto |
|---|---|
| Cobro | {Nombre} te debe Bs {monto} y vence {mañana / hoy / el viernes} |
| Pago | Vence {mañana / hoy}: {concepto}, Bs {monto} |
| Sueldo | Mañana cobras: Bs {monto} |
| Presupuesto 80 % | Ya usaste el 80 % de {categoría} este mes. Quedan Bs {monto} |
| Presupuesto 100 % | Pasaste el presupuesto de {categoría} en Bs {monto} |
| Cierre del día | ¿Cerramos el día? Anotaste {n} movimientos. |
| Cambio viejo | Actualiza tu tipo de cambio: tienes dólares guardados |

**Resumen en palabras (plantillas del narrador)**

| Situación | Frase |
|---|---|
| Dos categorías con gasto | Este mes gastaste más en {cat1} (Bs {a}) que en {cat2} (Bs {b}). |
| Con presupuesto | Te quedan {d} días y Bs {resto} del presupuesto. |
| Presupuesto pasado | Pasaste el presupuesto en Bs {exceso}. Quedan {d} días. |
| Vencimiento mañana | Mañana vence el préstamo de {nombre}: Bs {monto}. |
| Cobro mañana | {Nombre} debe pagarte mañana Bs {monto}. |
| Meta | A este ritmo llegas a «{meta}» en {mes}. |
| Ganancia cambiaria | Tus USD {usd} te costaron Bs {costo}. Hoy valen Bs {valor}: {+/-}Bs {dif} por el cambio. |

Reglas: no más de 3 frases; solo si el dato existe; sin adjetivos ni juicios («gastaste demasiado» está prohibido); montos con coma decimal y separador de miles con punto.

**Cobro por WhatsApp (editable)**

> Hola {nombre}, te escribo para recordarte los Bs {monto} que quedaron pendientes del {fecha}. ¿Cuándo puedes hacerme la transferencia? Gracias.

---

## 7. Prompts para Cursor

**Prompt maestro** (pégalo una vez al empezar el proyecto en Cursor):

```markdown
Lee completo `docs/BITACORA_SPEC.md` y `INFORME_BITACORA.md`. Vamos a implementar Bitácora por versiones. Reglas fijas: las de `.cursor/rules/bitacora.mdc`. No empieces a programar todavía: dime (1) si el estado real del código coincide con el informe (revisa `pubspec.yaml`, `lib/core/db/database.dart` y `lib/app/router.dart`), (2) qué paquetes nuevos necesitarías para la versión 1.4 y por qué, y (3) qué dudas tienes. Espera mi respuesta.
```

**Prompt por versión** (cambia `1.4` por la que toque):

```markdown
Implementa la versión 1.4 según la sección 5.1 de `docs/BITACORA_SPEC.md`, más los datos de la sección 5.5 que correspondan a esa versión.

Antes de escribir código, entrégame un plan numerado de pasos pequeños con los archivos que tocarás. Espera mi visto bueno.

Luego trabaja un paso a la vez:
1. Tablas y migración (esquema N) con su prueba de migración desde el esquema anterior.
2. Lógica pura en `lib/core/...` con pruebas unitarias.
3. Pantallas y textos (usa la sección 6 y los tokens del tema).
4. Integración en Resumen, Ajustes y navegación.

Después de CADA paso: `flutter analyze` y `flutter test`. Corrige antes de seguir.

No toques lo que no está en la versión. No cambies PIN, cifrado ni respaldo salvo que la sección lo pida. Los puntos marcados con ⚠️ son hipótesis: pruébalos y dime qué encontraste.

Al terminar, entrégame:
- lista de archivos creados y cambiados;
- la tabla de criterios de aceptación con ✅ / ❌ / «no probado en teléfono real» para cada punto;
- los pasos de prueba manual que debo hacer en mi Poco X8 Pro.
No marques ✅ lo que no ejecutaste.
```

**Pruebas manuales en el Poco por versión (pégalas en el chat de Cursor al final):**

| Versión | Qué probar tú |
|---|---|
| 1.4 | Crear cuenta nueva, anotar el código, respaldar, **desinstalar**, reinstalar y restaurar. Cambiar el reloj del teléfono 8 días y abrir la app: debe respaldar sola |
| 1.5 | Dictar 5 gastos distintos. Crear un recurrente para mañana y ver el aviso. Poner una alarma importante, bloquear el teléfono y cerrar la app desde Recientes |
| 1.6 | Activar la captura con tu banco y billetera, pagar un QR de Bs 5, confirmar la propuesta. Probar con el teléfono reiniciado |
| 1.7 | Comprar USD a un cambio, otros a otro, vender una parte y revisar la ganancia a mano. Crear una meta y aportar 3 veces |
| 1.8 | Mandarte un cobro por WhatsApp. Dividir una cuenta entre 3 |

---

## 8. Decisiones que quedan en tus manos

1. **Traer el tipo de cambio del BCB por internet:** sí 
2. **Hora del cierre del día** y si va activado desde el primer día
3. **¿Pasanaku?** si  Criterio sugerido: 5 o más lo usan.
4. **Fixtures de notificaciones:** junta 20 capturas anonimizadas de tu banco y tu billetera (borra nombres, números de cuenta y montos reales) antes de la 1.6.
5. **¿Lanzar a otras personas?** Hasta que lo decidas, no hay servidor, cuentas ni Play Store. Revisa también la normativa boliviana de datos personales con tus socios abogados antes de guardar datos de terceros en línea (no la investigué).

---

## 9. Lo que no está verificado

- Las tasas de interés del código ( es 2 % en cuenta comun,).
- Formatos reales de las notificaciones de tu banco y billetera.
- Si el paquete de carpetas SAF elegido funciona bien en tu Poco.
- Que `speech_to_text` reconozca bien montos y decimales hablados en `es_BO`.
- Cuánta gente usa pasanakus en la práctica.
- Políticas de Google Play para el acceso a notificaciones (solo si publicas allí).
- Todo el código de este archivo está **sin compilar ni probar**.
