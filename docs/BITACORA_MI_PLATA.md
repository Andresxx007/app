# Bitácora — «Mi plata»: Plan del mes + Ahorros

Documento de diseño (todavía no es la especificación para Cursor). Hecho el 4 de diciembre de 2026, sobre Bitácora 1.10.1.

**En una frase:** el día que cobras, Bitácora te ayuda a darle trabajo a cada boliviano (alquiler, servicios, pasajes, comida, combustible, ahorro), y desde ese momento te dice **cuánto puedes gastar hoy** y **si se viene un día de aprieto**. Los ahorros viven aparte, con un chanchito, una cuenta de ahorro o un plazo fijo, y nunca se mezclan con lo que gastas.

---

## 1. Veredicto: ¿es buena idea?

**Sí, y es probablemente lo más importante que le puedes agregar.** Es el centro de las finanzas personales: no se trata de saber cuánto gastaste, sino de decidir antes qué hará tu sueldo. Responde exactamente lo que pides: «me pagan, reparto mi plata y veo cuánto me queda para gastar».

**Pero hay tres cuidados, dichos sin diplomacia:**

1. **La app ya tiene la mitad de esto.** Ya existen presupuestos por categoría, pagos recurrentes, metas con «apartar», interés opcional por cuenta y «Hoy puedes gastar». Si construyes «Mi plata» como un módulo separado, vas a tener **dos sistemas de presupuesto** peleando y números que no coinciden. La idea correcta es **evolucionar lo que existe**, no agregar otro.
2. **La idea en sí no es nueva.** El método de «sobres» y los presupuestos que se planifican al cobrar existen hace años en apps conocidas (las conozco de memoria; no las revisé en esta sesión). Lo que sí puede ser distinto es la combinación: funciona sin internet, está pensado para Bolivia (Bs/USD, QR, fiados, combustible), se alimenta solo de tus pagos y **avisa antes** de que te falte plata. Eso es lo que hay que construir bien.
3. **Un plan solo vale si los datos son reales.** Si no registras tus gastos, «te quedan Bs 1.650» miente. Por eso el diseño incluye un **cuadre** (sección 3.7) que te dice cuándo lo que ves no coincide con lo que realmente tienes.

---

## 2. Qué ya existe y cómo se reutiliza

| Ya existe | En «Mi plata» se convierte en |
|---|---|
| Presupuestos por categoría | **Sobres variables** (comida, pasajes, combustible…). No se crea otra tabla de presupuestos para esto: se migran |
| Pagos recurrentes | **Sobres fijos** (alquiler, internet, luz). Monto y fecha salen de la recurrente; «Ya pagué» marca el sobre como pagado |
| Ingresos recurrentes | El **día de cobro** que dispara el plan |
| Metas con ritmo y «apartar» | **Chanchitos** (ahorro por objetivo) |
| Cuenta con interés opcional | **Cuenta de ahorro** (la misma opción, con más claridad) |
| «Hoy puedes gastar» | Pasa a calcularse **por sobre** y en total |
| Bandeja «Por confirmar» | Los intereses y el sueldo propuestos entran ahí, nada se registra solo |
| Espacios | Un plan por espacio solo si lo necesitas (por defecto, uno en «Personal») |
| Avisos de dinero (tope 3 por día) | Se suman «Hoy cobras: arma tu plan» y «Se viene un día de aprieto» |
| Narrador | Frases nuevas del plan (sección 8) |
| Libreta (fiados) y Garaje (si los construyes) | Los fiados pendientes y los gastos de combustible alimentan el plan |

---

## 3. PLAN DEL MES

### 3.1 La idea central: tu plata en tres partes

Todo lo que cobraste este mes se reparte en tres partes, siempre visibles:

```
┌ Mi plata · Diciembre ─────────────────────┐
│  Cobraste       Bs 4.800                   │
│                                            │
│  ◔  Comprometido   Bs 2.260   (fijos, ahorro, colchón)│
│  ◕  Para gastar    Bs 2.000   Bs 66 por día │
│  ◌  Por asignar    Bs 540                  │
│                                            │
│  Quedan 30 días  (día 1 del mes)           │
│  ⚠ Se viene un aprieto el día 18           │
└────────────────────────────────────────────┘
```

- **Comprometido:** lo que ya tiene dueño y no es para gastar libremente: alquiler, servicios, cuotas, ahorro y colchón.
- **Para gastar:** lo que queda en los sobres variables (comida, pasajes, combustible…). Es el número que importa en el día a día.
- **Por asignar:** plata que cobraste y todavía no le diste trabajo. La meta es dejarlo en cero, pero no es una obligación.

### 3.2 Los sobres

Un sobre es una porción del mes con nombre y monto. **Son virtuales: no mueven dinero**, solo reparten lo que ya tienes. Cuatro tipos:

| Tipo | Ejemplo | Cómo se llena y se gasta |
|---|---|---|
| **Fijo** | Alquiler, internet, luz | Monto y fecha vienen de la recurrente. Se «gasta» cuando registras el pago |
| **Variable** | Comida, pasajes, combustible | Tú pones el monto del mes. Se gasta con cada movimiento de esa categoría |
| **Ahorro** | Chanchito, cuenta de ahorro | Se «gasta» cuando haces el depósito o la transferencia |
| **Colchón** | Imprevistos | Un sobre variable sin categoría fija; sirve para absorber sorpresas |

Cada sobre muestra: **asignado**, **gastado** y **queda**. Sin colores de alarma ni reproches: si un sobre se pasa, dice «Pasaste por Bs 40» y ofrece **«Tomar de otro sobre»** en un toque.

**Cuando un sobre se pasa** (esto es lo que hace que el método no se rompa): la app ofrece mover plata de otro sobre con sobrante o de «Por asignar». Nada queda en rojo para siempre.

### 3.3 El día de cobro (menos de 30 segundos)

1. Registras o confirmas tu sueldo (la app lo propone el día que toca, gracias a la recurrente de ingreso).
2. Aparece: **«Llegó tu sueldo: Bs 4.800. ¿Armamos el plan del mes?»**
3. La app propone el plan **igual al del mes pasado** y, para los sobres variables, sugiere un monto según lo que realmente gastaste los últimos 3 meses.
4. Ajustas con botones + y −. «Por asignar» baja en vivo.
5. «Listo». El plan queda armado.

```
┌ Plan de diciembre ──────── Por asignar 540 ┐
│ FIJOS                                       │
│  Alquiler          1.200   día 5            │
│  Servicios           380   (luz, agua, net) │
│ PARA GASTAR                                 │
│  Comida          −  1.200  +   sugerido 1.150│
│  Pasajes         −    300  +                │
│  Combustible     −    500  +   desde Garaje │
│ AHORRO                                      │
│  Chanchito       −    480  +   10 % del sueldo│
│  Colchón         −    200  +                │
│            [ Copiar mes pasado ] [ Listo ]  │
└─────────────────────────────────────────────┘
```

### 3.4 Dinero que no llega junto (ingresos irregulares)

Si cobras sueldo y además comisiones o ventas (Fortis, Pris Studio), el plan **solo cuenta lo que ya recibiste**. El ingreso esperado aparece aparte como «Esperado», no se asigna y no infla «Para gastar». Cuando llega, la app pregunta «¿Lo sumamos al plan?».

### 3.5 La proyección: «Días de aprieto» (lo más útil y lo más distinto)

La app mira hacia adelante, día por día, con lo que ya sabe:
- tu saldo líquido de hoy (efectivo y cuentas que no son de ahorro),
- pagos fijos pendientes y sus fechas,
- préstamos que vencen y cobros que esperas,
- cierres de fiado,
- vencimientos de documentos del auto,
- ingresos esperados (marcados como esperados),
- y el gasto variable repartido por día.

Si en algún día el saldo proyectado baja del mínimo que tú elijas (por defecto 0, o el colchón), avisa **con anticipación**:

> «El día 18 vencen alquiler y servicios (Bs 1.580) y tu saldo proyectado sería Bs 240. Falta el cobro del día 25.»

```
Saldo proyectado
 Bs
 3.000 ┤●
       │  ╲___
 1.500 ┤      ╲___●            ● pago fijo
       │           ╲___        ◆ cobro esperado
   240 ┤               ╲●  ← aprieto (día 18)
     0 ┼──┬──┬──┬──┬──┬──┬──┬──
       1  5 10 15 20 25 30
```

No es predicción mágica: es aritmética sobre tus propios datos. Lo dice en pantalla: «Basado en lo que anotaste».

### 3.6 El camino del sueldo (la visualización distinta)

Un gráfico de flujo que muestra de dónde sale tu plata y adónde fue, con el plan al lado de la realidad:

```
 SUELDO 4.800 ─┬──▶ Alquiler   1.200  ▓▓▓▓▓▓ pagado
               ├──▶ Servicios    380  ▓▓▓▓░░
               ├──▶ Comida     1.200  ▓▓▓▓▓▓▓░  (gastado 1.050)
               ├──▶ Pasajes      300  ▓▓░░░░
               ├──▶ Combustible  500  ▓▓▓▓░░
               └──▶ Chanchito    480  ▓▓▓▓▓▓ depositado
```

Al cerrar el mes se muestra **plan vs. real**, sin juicios: «Planeaste Bs 1.200 en comida y gastaste Bs 1.350».

### 3.7 El cuadre (para que el número sea honesto)

El día que armas el plan y de vez en cuando, la app compara dos cifras:
- **Lo que tienes realmente:** saldo de efectivo y cuentas (sin ahorro).
- **Lo que el plan dice que tienes:** «Para gastar» + «Comprometido pendiente» + «Por asignar».

Si difieren, lo dice: **«Hay Bs 85 que el plan no explica. Puede ser un gasto sin anotar.»** y ofrece «Registrar un gasto» o «Ajustar el saldo». Sin esto, el plan se desvía en silencio.

### 3.8 Cierre del mes

El último día (o el día que elijas) aparece una tarjeta:
- Plan vs. real por sobre.
- **Sobrantes:** «Te sobraron Bs 120 en comida y Bs 40 en pasajes. ¿Los pasas al chanchito?» (un toque).
- Los sobres variables pueden **arrastrar** su sobrante al mes siguiente o devolverlo a «Por asignar»; lo eliges por sobre.
- Se arma sola la **propuesta del plan del mes siguiente**.

### 3.9 Cómo se calcula (todo en centavos enteros)

Para cada sobre: `asignado` (P), `gastado` (S) y `queda` (R = P − S; puede ser negativo).

- **Por asignar** = ingresos recibidos del mes + saldo que traes (opcional) − Σ asignado de todos los sobres.
- **Para gastar** = Σ queda de los sobres variables.
- **Por día** = Para gastar ÷ días que quedan del mes (incluyendo hoy), división entera hacia abajo.
- **Comprometido** = Σ queda de los sobres fijos, de ahorro y de colchón todavía sin gastar.

**Ejemplo para las pruebas** (colchón fuera de «Para gastar», que es lo recomendado): sueldo 4.800 (480.000 centavos). Sobres: alquiler 1.200, servicios 380, pasajes 300, comida 1.200, combustible 500, chanchito 480, colchón 200 → suman 4.260; **Por asignar = 540**.
- **Día 1** (30 días): Comprometido = 1.200 + 380 + 480 + 200 = 2.260; Para gastar = 300 + 1.200 + 500 = 2.000; **Bs 66,66 por día** (200.000 ÷ 30 = 6.666 centavos). Total: 2.260 + 2.000 + 540 = 4.800 ✓.
- **Día 5** (quedan 26 días contando hoy), con el alquiler pagado y 350 gastados en comida: Para gastar = 300 + 850 + 500 = 1.650 → **Bs 63,46 por día** (165.000 ÷ 26 = 6.346 centavos).
- *Variante si decides que el colchón sí es para gastar:* el día 5 queda 1.850 → Bs 71,15 por día.

### 3.10 Reglas de honestidad

- Nada se mueve solo: el plan es una **agenda del dinero**, no una orden.
- Los fijos usan el monto de la recurrente, pero si pagas otro monto, se registra el real y la diferencia se ve.
- Los fiados (Libreta) cuentan **al fiar**, no al pagar, igual que en el diseño anterior; si no construyes Libreta, no aplica.
- Moneda: el plan es en **Bs**. Tus dólares y tu ahorro en dólares quedan fuera de «Para gastar», salvo que elijas incluirlos con tu tipo de cambio guardado.

### 3.11 Modo simple y modo completo

Para que nadie se pierda: **modo simple** muestra solo «Para gastar hoy» y los fijos del mes, sin sobres; **modo completo** muestra todo lo anterior. Un interruptor en Ajustes. Por defecto, el simple hasta que armes tu primer plan.

---

## 4. AHORROS

### 4.1 La idea central

Separar la plata que **no vas a gastar** de la que sí, para que no se mezclen en «Para gastar». Tres formas de guardar, con un mismo lugar para verlas:

| Forma | Qué es | Dinero real | Interés |
|---|---|---|---|
| **Chanchito** | Una meta de ahorro con nombre (viaje, emergencia, moto) | Opcional: puede ser solo una reserva virtual dentro de una cuenta, o efectivo físico que guardas aparte | No |
| **Cuenta de ahorro** | Tu caja de ahorro del banco | Sí, es una cuenta real de la app | Sí, si lo activas |
| **Plazo fijo (DPF)** | Dinero inmovilizado con fecha de vencimiento | Sí | Sí, al vencimiento |

### 4.2 Pantalla de Ahorros

```
┌ Ahorros ──────────────────── Total Bs 6.320 ┐
│                                              │
│   🐷  Emergencia            Bs 1.480 / 5.000 │
│       ▓▓▓░░░░░░░  29 %                       │
│       A este ritmo llegas en agosto          │
│       [ + Depositar ]                        │
│                                              │
│   🏦  Caja de ahorro BNB    Bs 3.200         │
│       Tasa que tú pusiste: 2 % anual         │
│       Interés propuesto este mes: Bs 5,30    │
│       [ Confirmar ] [ Corregir ]             │
│                                              │
│   📅  Plazo fijo            Bs 1.640         │
│       Vence el 12 de junio · recibirás ≈ ... │
│                                              │
│   Tu colchón cubre 1,4 meses de tus gastos   │
└──────────────────────────────────────────────┘
```

### 4.3 Chanchito

- Tiene nombre, objetivo opcional, fecha opcional y un dibujo de chanchito que **se va llenando**: cuando depositas, cae una moneda con una animación corta.
- **Depositar** ofrece dos caminos: «Solo apartar» (reserva virtual, no mueve plata) o «Mover plata a mi cuenta de ahorro» (hace la transferencia real entre tus cuentas). El texto aclara cuál es cuál: **«Apartar no mueve tu dinero»**.
- **Regla opcional:** «Apartar Bs 480 cada vez que cobro». Se une al sobre de ahorro del plan.
- Ritmo: «A este ritmo llegas en agosto» (el mismo cálculo de las metas con ritmo que ya existe).
- Sin rachas, puntos ni medallas, por la regla «sin culpa» de la app. La recompensa visual es la moneda y el llenado.
- **Sacar plata del chanchito** se permite sin sermón; queda en el historial.

### 4.4 Cuenta de ahorro e intereses (honesto)

- Tú escribes la **tasa anual** y, si aplica, si capitaliza mensualmente. La app **no trae ni asume ninguna tasa**.
- Cada mes propone el interés estimado como **propuesta que tú confirmas o corriges** (entra a «Por confirmar», nunca se inserta sola).
- Cuando corriges con el interés real que te pagó el banco, la app calcula tu **tasa efectiva real** («Tu banco te está pagando ≈ 1,9 % anual») y la usa en las proyecciones. Así aprende de la realidad y no de un número escrito en el código.
- **Proyección:** «Con Bs 100 al mes durante 12 meses y 2 % anual tendrías ≈ Bs 2.231 (de los cuales ≈ Bs 31 son interés)». Ejemplo de cálculo, no de una tasa real.
- **Contexto de inflación, sin sermón:** una nota fija al lado de la proyección dice: «Si los precios suben más que tu tasa, tu dinero compra menos aunque el saldo suba». La inflación a 12 meses fue 7,08 % en octubre de 2026 ([Correo del Sur](https://correodelsur.com/economia/20261118/la-inflacion-en-bolivia-se-reduce-a-7-08-segun-el-ministerio-de-economia.html), con datos del INE). El campo para anotar la inflación que quieres usar es opcional y lo escribes tú.

### 4.5 Plazo fijo

- Datos: capital, tasa anual, plazo en días, fecha de inicio. Calcula el interés al vencimiento y la fecha.
- Aviso 7 días antes y el día del vencimiento.
- Al vencer, propone el movimiento (capital + interés) para que lo confirmes; «Renovar» reinicia el plazo.
- El banco manda: si el monto real es distinto, corriges y la app aprende.

### 4.6 Colchón

Una tarjeta opcional: «Tu colchón cubre 1,4 meses de tus gastos», calculada con tu ahorro líquido dividido entre tu gasto mensual promedio de los últimos 3 meses. Sin «bien» ni «mal»: solo el dato.

### 4.7 Lo que NO hacen los Ahorros

- No traen tasas de internet. **El BCB publica semanalmente las tasas pasivas de caja de ahorro y plazo fijo** (hay un documento por semana en bcb.gob.bo, p. ej. la [semana del 26 de oct al 1 de nov de 2026](https://www.bcb.gob.bo/webdocs/tasas_interes/Tss_ACTyPAS_04.11.26.pdf)), pero **no pude leer las cifras** porque la tabla se extrae sin etiquetas. La app no debe asumirlas: las escribes tú, con tu banco.
- No gamifican (sin rachas ni insignias).
- No invierten por ti ni recomiendan productos.
- No conectan con tu banco.

---

## 5. Lo que lo hace distinto (sin exagerar)

| Idea | Por qué importa |
|---|---|
| **Días de aprieto** | Avisa de un problema de caja *antes* de que ocurra, usando fijos, préstamos, fiados y documentos |
| **El cuadre** | Dice cuándo el plan no coincide con tu plata real. Casi ninguna app lo reconoce |
| **Sobres que se alimentan solos** | Con la captura automática de pagos QR, los sobres se gastan sin que escribas nada (con tu confirmación) |
| **Sugerencias a partir de tus gastos reales** | Sin IA: promedios de los últimos 3 meses; combustible desde Garaje |
| **Cierre del mes en un toque** | Sobrantes al chanchito, plan siguiente armado |
| **Tasa efectiva real** | Tus ahorros se proyectan con lo que tu banco realmente paga |
| **Chanchito animado** | El detalle visual que hace agradable ahorrar, sin gamificar |
| **Todo sin internet y sin cuentas** | Tu plata no sale de tu teléfono |

La parte «única» es la **combinación para Bolivia** y la honestidad con los datos, no cada pieza suelta.

---

## 6. Datos

Se reutilizan tablas existentes y se agrega lo mínimo:

```
MonthPlans      id, month (yyyy-MM), spaceId?, incomeReceivedCents, carryoverCents, mode (simple|full),
                status (open|closed), closedAt?
PlanEnvelopes   id, planId, kind (fixed|variable|savings|buffer), name, categoryId?,
                recurringRuleId?, savingsPocketId?, plannedCents, rollover (carry|release)
```

- Los **gastados** de un sobre no se guardan: se calculan desde los movimientos de su categoría (o del pago de su recurrente) dentro del mes.
- Los **sobres variables migran** de la tabla de presupuestos existente: el plan de cada mes se arma con los montos de los presupuestos actuales. Cursor debe auditar la tabla `Budgets` y decidir si se reutiliza directamente o se enlaza (sin duplicar montos).
- **Ahorros:** `SavingsPockets` (chanchitos: nombre, objetivo, fecha, tipo de respaldo virtual/cuenta, accountId?) usando las metas con aportes que ya existen donde sea posible; las cuentas de ahorro usan las columnas de interés que ya existen; `TermDeposits` (plazo fijo: capital, tasa en puntos básicos, días, inicio, accountId?, estado).
- Dinero en centavos enteros, tasas en puntos básicos, fechas en UTC como el resto.

---

## 7. Hoja de ruta y orden

**Recomendación:** hacer «Mi plata» **antes** de Libreta y Garaje. Es lo más valioso, y los otros dos módulos le dan datos (fiados pendientes, combustible estimado), no al revés.

| Versión | Contenido | Riesgo |
|---|---|---|
| **1.11** | **Plan del mes**: migrar presupuestos a sobres, día de cobro, tres partes, «Para gastar hoy», cierre del mes, cuadre | Alto: toca presupuestos, «Hoy», reportes |
| **1.12** | **Proyección y «días de aprieto»**, «camino del sueldo», avisos | Medio |
| **1.13** | **Ahorros**: chanchito con animación, cuenta de ahorro con interés propuesto y tasa efectiva real | Medio |
| **1.14** | **Plazo fijo y colchón** | Bajo |
| 1.15+ | Libreta y Garaje (los diseños anteriores, con sus esquemas reordenados) | — |
| 2.0 | Grupos por archivo | Alto |

Los números de esquema del documento de Libreta y Garaje se **corren** (pasan de 11–13 a lo que toque después de estas versiones); Cursor los asigna al construir.

**Antes de empezar:** sigue pendiente la prueba de la 1.10.1 en tu Poco (restauración en limpio, captura y avisos de noche). «Mi plata» se apoya en presupuestos, recurrentes y avisos; si algo de eso falla, se arrastra.

---

## 8. Textos listos para pegar

| Dónde | Texto |
|---|---|
| Hoy, día de cobro | Llegó tu sueldo: Bs {monto}. ¿Armamos el plan del mes? |
| Tres partes | Comprometido · Para gastar · Por asignar |
| Por día | Para gastar hoy: Bs {monto} |
| Sobre pasado | Pasaste por Bs {monto}. ¿Tomar de otro sobre? |
| Cuadre | Hay Bs {monto} que el plan no explica. Puede ser un gasto sin anotar. |
| Aprieto (aviso) | El día {n} vencen Bs {monto} y tu saldo proyectado sería Bs {saldo}. |
| Aprieto, aclaración | Basado en lo que anotaste. |
| Cierre del mes | Te sobraron Bs {monto}. ¿Los pasas a {chanchito}? |
| Plan vs real | Planeaste Bs {a} en {sobre} y gastaste Bs {b}. |
| Apartar | Apartar no mueve tu dinero. |
| Moneda | Esta moneda cayó en tu chanchito. |
| Interés propuesto | Interés propuesto: Bs {monto}. Confírmalo o corrígelo con lo que te pagó tu banco. |
| Tasa efectiva | Tu banco te está pagando ≈ {x} % anual. |
| Inflación (nota) | Si los precios suben más que tu tasa, tu dinero compra menos aunque el saldo suba. |
| Plazo fijo | Vence el {fecha}. Recibirás ≈ Bs {monto}. |
| Colchón | Tu colchón cubre {x} meses de tus gastos. |
| Ingreso esperado | Esperado: Bs {monto}. Se suma al plan cuando llegue. |
| Modo simple | Ver solo lo esencial |

Reglas del narrador: máximo 3 frases, solo con datos reales, sin adjetivos ni juicios.

---

## 9. Pruebas obligatorias (para la especificación)

1. El ejemplo de 3.9 (con y sin colchón como variable) da exactamente 71,15 y 63,46 por día.
2. **Por asignar** nunca cuenta un ingreso esperado, solo recibido.
3. Pagar una recurrente fija con un monto distinto actualiza el «gastado» del sobre con el monto real.
4. Un gasto que sobrepasa un sobre muestra «Pasaste por…» y «Tomar de otro sobre» mueve la plata sin cambiar saldos de cuentas.
5. Los sobres son virtuales: ninguna operación del plan crea movimientos ni cambia saldos, salvo un depósito que el usuario elija mover de verdad.
6. **Proyección:** con eventos conocidos, el día de menor saldo y su monto coinciden con un cálculo manual en 3 casos.
7. **Cuadre:** si el saldo real y el del plan difieren, muestra la diferencia exacta; si coinciden, no muestra nada.
8. Los sobres variables migrados desde presupuestos conservan monto y categoría; **ningún presupuesto existente se pierde**.
9. Interés propuesto: nunca se inserta sin confirmar; al corregir, la tasa efectiva se recalcula.
10. Plazo fijo: interés al vencimiento correcto en 3 casos hechos a mano; aviso a 7 días y al vencer.
11. Mes con 28, 29, 30 y 31 días: «Por día» usa los días reales restantes.
12. Dinero en centavos enteros en todas las operaciones.

---

## 10. Decisiones tuyas

1. **¿Cuándo cobras?** Una vez al mes, quincenal o variable. Cambia el plan (mensual o por quincena).
2. **¿Tu colchón cuenta como «Para gastar»?** Recomendado: **no**, o sea, es un sobre aparte.
3. **¿Los fiados y el combustible entran al plan ahora o después?** Recomendado: después, cuando existan Libreta y Garaje.
4. **¿Un plan por espacio** (Personal, Pris Studio, Fortis) **o uno solo?** Recomendado: uno solo al principio.
5. **¿Modo simple por defecto?** Recomendado: sí, hasta armar el primer plan.
6. **¿Cuenta de ahorro con interés ahora o solo chanchito?** Recomendado: ambas en la 1.13, pero la tasa siempre la escribes tú.
7. **¿Dónde vive «Mi plata»?** Recomendado: como entrada principal (reemplazando «Presupuestos»), con Libreta y Garaje dentro de «Más».

---

## 11. Lo verificado y lo que no

**Verificado**
- La inflación a 12 meses fue 7,08 % en octubre de 2026 y la acumulada de enero a octubre 6,03 % (Correo del Sur, con datos del INE y el Ministerio de Economía: [artículo](https://correodelsur.com/economia/20261118/la-inflacion-en-bolivia-se-reduce-a-7-08-segun-el-ministerio-de-economia.html) y [otro](https://correodelsur.com/economia/20261106/ine-la-inflacion-en-bolivia-sube-al-6-03-hasta-octubre.html)).
- El BCB publica cada semana las tasas pasivas efectivas de caja de ahorro y de plazo fijo por plazo (30 a 1.080 días), en moneda nacional, como promedios ponderados ([documento de la semana 26 oct–1 nov 2026](https://www.bcb.gob.bo/webdocs/tasas_interes/Tss_ACTyPAS_04.11.26.pdf)).

**No verificado**
- Las **cifras** de esas tasas (no se pudieron leer), y por tanto cualquier tasa de ejemplo del documento es solo ilustrativa.
- Si hay impuestos sobre los intereses de cajas de ahorro o plazos fijos para tu caso (la app no los asume; es un campo opcional que tú llenas).
- Qué funciones exactas tienen hoy las apps de presupuesto conocidas.
- Todo es diseño: no hay código, ni se probó nada.

---

## 12. Siguiente paso

Si apruebas el diseño (o lo ajustas con las decisiones de la sección 10), preparo la **especificación para Cursor**: tablas completas, la lógica de sobres y proyección en código de referencia, las pruebas de la sección 9 y un prompt por versión, igual que en las fases anteriores. Si antes prefieres verlo, puedo hacer los mockups de «Plan del mes», «día de cobro» y «Ahorros con chanchito».
