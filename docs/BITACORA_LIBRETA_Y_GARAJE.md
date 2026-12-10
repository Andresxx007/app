# Bitácora — Libreta y Garaje: diseño de dos módulos nuevos

Documento de diseño **aprobado** el 3 de diciembre de 2026 (dueño). Base: Bitácora 1.10.4 + rama `feature/2.0` (esquema 11 = grupos). La especificación de implementación está en `docs/SPEC_1_11_LIBRETA.md` (y luego SPEC_1_12 / SPEC_1_13).

**En una frase:**
- **Libreta** es donde anotas lo que tienes que comprar y lo que te fían, hasta que lo pagas.
- **Garaje** es la bitácora de tu vehículo: cuánto gasta, cuánto rinde, qué toca revisar y qué documentos vencen.

Los dos hablan con lo que ya existe (gastos, presupuestos, «Hoy», avisos, dictado, recibos, espacios), pero **no son pestañas nuevas obligatorias**: se pueden activar o esconder en Ajustes → Módulos.

---

## 1. Nombres

| Módulo | Nombre propuesto | Por qué | Alternativas descartadas |
|---|---|---|---|
| Listas + fiados | **Libreta** | En Bolivia, «la libreta» es el cuaderno donde la tienda apunta lo que fías. Una sola palabra cubre listas y deudas con tiendas | «Apuntes» (suena a notas sueltas), «Mis cuentas» (se confunde con las cuentas bancarias) |
| Dentro de Libreta | **Listas** y **Fiados** | Cada una dice exactamente qué es | «Cuentas abiertas» (técnico) |
| Vehículo | **Garaje** | Si tienes un auto y una moto, ya cabe; «Mi auto» se queda corto | «Mi auto» |

Ya existe la sección **Notas** (notas de voz a texto). No se mezcla: Notas es texto libre; Libreta son listas con casillas y montos, y deudas.

---

## 2. LIBRETA

### 2.1 Idea central

Anotar es barato, olvidar es caro. Dos situaciones muy comunes que hoy no tienen dónde vivir:
1. **Lo que voy a comprar** (mercado, materiales de Pris Studio, pendientes del hogar).
2. **Lo que me fían** (la tienda de la esquina, la carnicería, el mecánico) y que pago de golpe a fin de mes.

Lo que hace útil a la Libreta y no solo un cuaderno: **conecta las dos con tu dinero**. Cuando terminas una compra, la app te pregunta si la pagaste o te la fiaron, y de ahí sale el gasto, el presupuesto y el aviso del día de pago.

### 2.2 Listas

**Qué es:** una lista de cosas con casilla. Sirve para compras, pendientes o cualquier cosa que quieras tachar.

**Qué puede hacer**
- Crear listas con nombre («Mercado de la semana», «Perlas y hilo para Pris Studio»).
- Agregar cosas rápido: escribir o dictar («agrega leche y pan»).
- Cada cosa tiene: texto, cantidad (opcional) y precio estimado (opcional). Un interruptor «Mostrar precios» en cada lista, para que una lista simple no estorbe con campos.
- Marcar al comprar. Lo marcado baja al final.
- **Total estimado** de la lista, si pusiste precios.
- **Plantillas:** una lista recurrente («Mercado semanal») se puede «Usar de nuevo»: se copia sin marcas y con los precios de la última vez.
- **Compartir** por WhatsApp como texto (menú de compartir; no se envía solo).
- **Terminé la compra:** pide cuánto pagaste y cómo: ver 2.4.

**Lo que NO hace:** no es colaborativa en tiempo real (eso es la 2.0), no escanea productos ni compara precios de tiendas.

### 2.3 Fiados

**Qué es:** una cuenta abierta con un lugar o persona a quien le debes por cosas que te fiaron. Cada cuenta es un hilo: cargos (lo que fías) y pagos (lo que abonas), con el saldo siempre a la vista.

**Pantalla de una cuenta**

```
┌ Tienda doña Rosa ─────────────── ⋮ ┐
│  Debes   Bs 420,50                  │
│  Cierre: día 30 · faltan 6 días     │
│  ▓▓▓▓▓▓▓▓░░  80 % de tu tope Bs 500 │
│                                     │
│  [ + Fié algo ]   [ Pagar ]         │
│                                     │
│  Diciembre                          │
│  24 dic  Pan y leche        Bs 18   │
│  22 dic  Gaseosa 2 L        Bs 12   │
│  20 dic  Mercado            Bs 95   │
│  ...                                │
│  Noviembre  (pagado el 30 nov)      │
└─────────────────────────────────────┘
```

**Qué puede hacer**
- **Cuenta por lugar o persona** con: nombre, día de cierre (por ejemplo 30 o «último del mes»), tope opcional («no pasarme de Bs 500»), categoría habitual, espacio.
- **Anotar un cargo en 5 segundos:** monto + concepto. Por voz: «fié 25 en la tienda de doña Rosa».
- **Foto de la libreta de la tienda** (o del ticket), cifrada, usando lo mismo que ya hacen los recibos.
- **Pagar:** total o parcial. El pago crea el movimiento en la cuenta que elijas, previa confirmación (nada se registra solo).
- **Cierre del mes:** al llegar el día de cierre, la app te muestra el resumen y te recuerda un día antes («Mañana cierras en la tienda de doña Rosa: debes Bs 420,50»).
- **Cuadrar con la tienda:** al cerrar, escribes cuánto te cobran. La app te dice la diferencia con lo que tú anotaste («Tú anotaste Bs 420,50, la tienda cobra Bs 455. Diferencia: Bs 34,50») y te muestra tus cargos para revisar. Esto evita pagar de más y es lo que ningún cuaderno de papel hace.
- **Tope y avisos neutros:** a 80 % y 100 % de tu tope, un aviso. Sin juicios.
- **Historial por mes**, con el total fiado y pagado.

**Dirección de la cuenta.** El modelo de datos incluye desde el inicio «yo debo» y «me deben». La primera versión construye solo **«yo debo»**. «Me deben» (por ejemplo, clientas de Pris Studio que pagan después) queda para después, solo si lo necesitas, porque ya existen los préstamos prestados para casos simples.

### 2.4 Cómo se conectan Listas, Fiados y tu dinero

**Terminé la compra:**

```
¿Cómo la pagaste?
  ( ) La pagué ahora   → elige cuenta → se registra el gasto (con tu confirmación)
  ( ) Me la fiaron     → elige la tienda → se anota un cargo en esa cuenta
Total real: Bs [ 212,00 ]    (estimado: Bs 180,00)
```

- Si la pagaste, nace un gasto normal con la categoría de la lista.
- Si te la fiaron, nace un cargo en el Fiado.
- La app dice «Estimaste Bs 180 y pagaste Bs 212» (sin juicio) y la próxima vez usa los precios reales.

### 2.5 La regla contable (lo más delicado de la Libreta)

Cuando te fían, hay dos momentos: **cuando consumes** y **cuando pagas**. Si la app cuenta el gasto solo al pagar, un mes sale un golpe enorme que no representa lo que gastaste ese mes, y el presupuesto de Comida queda mentiroso.

**Regla propuesta:**
- El **gasto por categoría** (reportes, presupuesto, «Hoy puedes gastar», narrador) se cuenta **cuando se anota el cargo**, en su fecha.
- El **saldo de tus cuentas** baja **cuando pagas**.
- El pago **no cuenta de nuevo como gasto**: es el pago de una deuda.
- Mientras no pagues, Resumen muestra una línea «Fiado pendiente: Bs 420,50», y «Hoy puedes gastar» la tiene en cuenta como dinero comprometido.

**Ejemplo que debe cumplirse (prueba obligatoria):** fías Bs 100 el día 5 (categoría Comida) y pagas Bs 100 el día 30. Resultado: gasto del mes en Comida = 100 (no 200); saldo de la cuenta baja 100 el día 30; el presupuesto de Comida consumió 100 el día 5.

**Riesgo:** esto toca varias consultas que ya existen (reportes, presupuestos, Resumen, Hoy, CSV, narrador). Un error aquí hace que el dinero «no cuadre». Por eso lleva pruebas específicas y se construye en un paso aparte (ver 5).

### 2.6 Datos

```
ShoppingLists   id, name, spaceId?, categoryId?, showPrices, isTemplate, status (open|done), createdAt
ListItems       id, listId, text, qty?, unit?, estPriceCents?, realPriceCents?, checked, sortOrder
OpenTabs        id, name, direction (owe|owed), closingDay (1–31 | 0 = último), limitCents?, currency,
                categoryId?, spaceId?, archived
TabEntries      id, tabId, kind (charge|payment), date, description, amountCents,
                categoryId?, transactionId? (el movimiento del pago), attachmentId?
```

Saldo de una cuenta = cargos − pagos, siempre **calculado**, no guardado. Montos en centavos enteros.

---

## 3. GARAJE

### 3.1 Idea central

Un auto cuesta mucho más que la gasolina, y casi nadie sabe cuánto. Garaje responde cuatro preguntas con los datos que ya anotas:
1. **¿Cuánto gasto en combustible y cuánto rinde mi auto?** (km por litro, costo por kilómetro).
2. **¿Qué toca revisar y cuándo?** (aceite, llantas, frenos…).
3. **¿Qué documentos vencen?** (SOAT, inspección técnica, impuesto, licencia).
4. **¿Cuánto me cuesta de verdad tenerlo?** (todo junto, por kilómetro).

Cada gasto del auto es **también un gasto normal** de Bitácora: entra a tus presupuestos y a tus reportes. Garaje solo le agrega kilómetros, litros y recordatorios.

**Inspiración:** el dashboard de la captura (gasto de combustible del mes, distancia, consumo, costo por km, desglose de gastos, acciones rápidas). La diferencia: aquí todo está pensado para Bolivia (GNV, carga por monto, precios que cambian, documentos locales) y funciona sin internet.

### 3.2 Pantalla principal de un vehículo

```
┌ Garaje ─────────────────────────────────┐
│ Toyota Corolla · 48.250 km     [ ⋮ ]    │
│ Gasolina                                │
├─────────────────────────────────────────┤
│  Diciembre                              │
│  Combustible   Bs 640    Distancia 780 km│
│  Litros        92 L      Rinde 8,5 km/L  │
│  Costo por km  Bs 0,82                  │
├─────────────────────────────────────────┤
│  [ ⛽ Cargar ] [ 🧾 Gasto ] [ 🔧 Servicio ]│
│  [ 📍 Actualizar km ]                    │
├─────────────────────────────────────────┤
│  Próximo                                │
│   SOAT vence en 18 días                 │
│   Cambio de aceite: faltan 600 km       │
│   (≈ 3 semanas a tu ritmo)              │
├─────────────────────────────────────────┤
│  Gasto por semana  ▃▅▇▆   Desglose  ◔   │
│  Combustible 60 % · Mantenimiento 19 %  │
│  Documentos 13 % · Otros 8 %            │
├─────────────────────────────────────────┤
│  Actividad reciente                     │
│   2 dic  Carga 11,2 L · Bs 78           │
│   28 nov Parqueo · Bs 6                 │
└─────────────────────────────────────────┘
```

Un conmutador cambia entre **km/L** y **L/100 km** (para el GNV, **km/m³**).

### 3.3 Vehículos

Cada vehículo tiene: nombre, tipo (auto, camioneta, moto…), combustible (gasolina, diésel, GNV o **bicombustible** gasolina + GNV), kilometraje inicial, capacidad del tanque (opcional) y espacio por defecto (por ejemplo «Fortis» si lo usas para viajes de trabajo). Puedes tener varios.

### 3.4 Cargar combustible (la acción más usada)

En Bolivia casi todos piden «cárgueme 100 bolivianos», no «20 litros». Por eso el formulario se puede llenar **por monto o por litros**:

```
⛽ Cargar combustible
  Pagué      Bs [ 100 ]        o   Litros [ ___ ]
  Precio por litro   Bs [ 6,96 ]  (el de tu última carga)
  Litros (calculados)  14,37 L
  Kilometraje        [ 48.390 ] km
  Tanque lleno       [ Sí ]
  Estación           [ opcional ]
  Cuenta [ Efectivo ]   Espacio [ Personal ]
  📷 Factura (opcional)
  [ Guardar ]
```

- Con **solo monto + kilometraje** se guarda en 5 segundos. El precio por litro se recuerda de la última carga.
- Por voz: «cargué 100 de gasolina» abre este formulario con el monto ya puesto (se usa el mismo dictado de ahora).
- Al guardar se crea un **gasto** en la categoría «Combustible», con tu confirmación como en el resto de la app.
- **Precio por litro guardado en cada carga**, nunca como constante. Esto importa: en 2026 los precios cambiaron varias veces. En julio se hablaba de congelamiento (gasolina Bs 6,96 y diésel Bs 9,80, [según Infobae](https://www.infobae.com/america/2026/07/13/bolivia-congela-el-precio-del-combustible-por-seis-meses-en-medio-de-la-crisis-de-abastecimiento-y-calidad/)), y en la última semana de noviembre el diésel pasó de Bs 17,95 a 20,57 y bajó a 18,86 ([eju.tv](https://eju.tv/?p=5160431)). El precio actual de la gasolina no lo verifiqué: la app no debe traerlo de ningún lado; lo escribes tú.
- **GNV:** la unidad es el metro cúbico, no el litro. El formulario cambia las etiquetas según el combustible del vehículo.
- **Bicombustible:** cada carga dice qué combustible fue. El **costo por km** siempre se puede calcular; el rendimiento (km/L) se calcula por combustible.

### 3.5 Cómo se calcula el consumo (método «tanque lleno a tanque lleno»)

Es el método estándar y el único fiable cuando no tienes lectura del computador del auto.

- Se mide **entre dos cargas con tanque lleno**: litros cargados desde la anterior lleno hasta esta (incluidas las cargas parciales del medio) ÷ kilómetros recorridos entre las dos.
- Ejemplo: lleno a 48.000 km; cargas parciales de 10 L y 8 L; lleno a 48.450 km con 22 L. Litros = 10 + 8 + 22 = 40 L; distancia = 450 km; **11,25 km/L** (8,9 L/100 km).
- El **costo por km** = gasto en combustible del período ÷ kilómetros del período. No exige tanque lleno.
- Cantidades en enteros: litros en mililitros, distancia en kilómetros, dinero en centavos. Los promedios se calculan al mostrarlos.

**Cuidados con los datos (esto evita números absurdos):**
- El kilometraje no puede ser menor que el anterior: se avisa.
- Si un tanque rinde menos de 40 % o más de 250 % de tu promedio, la app pregunta «¿Olvidaste registrar una carga o el kilometraje es correcto?» antes de contarlo.
- Sin dos cargas con tanque lleno todavía, la app muestra «Necesito una carga más con tanque lleno para calcular el rendimiento», no un número inventado.
- Editar o borrar una carga recalcula todo.

### 3.6 Mantenimiento

- **Plan de mantenimiento** por vehículo: cada tarea con intervalo por kilómetros, por tiempo o por ambos («cada 5.000 km o 6 meses, lo que ocurra primero»).
- Tareas de ejemplo para empezar (todas editables): cambio de aceite y filtro, filtro de aire, rotación de llantas, alineación y balanceo, pastillas de freno, batería, refrigerante, correa de distribución. **Los intervalos de ejemplo son valores de referencia, no una norma**: dice «Revisa el manual de tu auto».
- **Cuándo toca:** se calcula desde el último servicio y tu ritmo real de kilómetros por día («faltan 600 km, unas 3 semanas a tu ritmo»).
- **Registrar un servicio:** fecha, kilometraje, costo, taller y notas, con foto de la factura. Crea el gasto en «Mantenimiento del auto» y reinicia la cuenta regresiva de esa tarea.
- Aviso cuando falten pocos kilómetros o días, con el mismo planificador de avisos de dinero de la 1.5b (tope de 3 por día).

### 3.7 Documentos y vencimientos

Documentos que tienen fecha de vencimiento: **SOAT**, **inspección técnica vehicular**, **impuesto anual del vehículo**, **licencia de conducir**, seguro adicional. Cada uno con fecha, costo y aviso (por defecto 30, 7 y 1 días antes).

Lo que verifiqué sobre estos trámites ([eju.tv](https://eju.tv/2025/12/este-31-de-diciembre-concluye-el-plazo-para-realizar-la-inspeccion-tecnica-vehicular-y-adquirir-el-soat/)): para 2025, la inspección técnica vehicular y el SOAT vencían el 31 de diciembre, y la Policía anunció controles desde el 1 de enero de 2026. Lo que **no pude confirmar**: cada cuánto se renuevan en general, si la «roseta» sigue vigente y cómo se llama o cuándo vence el impuesto municipal en tu ciudad. Por eso **las fechas siempre las escribes tú** y la app no asume ningún calendario.

Pagar un documento crea el gasto en «Documentos del auto» y deja la fecha de vencimiento pendiente de actualizar (la app te pregunta la nueva).

### 3.8 Otros gastos del auto

Parqueo, lavado, peajes, multas, repuestos y accesorios: «Gasto» desde el Garaje. Es un gasto normal con categoría y vehículo, sin kilometraje obligatorio.

### 3.9 Lo que Garaje te dice (con la regla «sin juicios» de la app)

- «Este tanque rindió 9,1 km/L. Tu promedio es 10,4.»
- «En diciembre gastaste Bs 640 en combustible: Bs 0,82 por kilómetro.»
- «Tu auto te ha costado Bs 1,35 por kilómetro este año, contando combustible, mantenimiento y documentos.» (**costo real por km**: incluye todo lo que anotaste, no incluye depreciación).
- Comparación por estación **solo con 3 o más tanques en cada una**: «Con la estación X rindió 10,8 km/L (4 tanques); con la Y, 9,6 km/L (3 tanques)». Una sola carga no dice nada, y la app lo respeta.

**Sobre la calidad del combustible:** según [Infobae](https://www.infobae.com/america/2026/07/13/bolivia-congela-el-precio-del-combustible-por-seis-meses-en-medio-de-la-crisis-de-abastecimiento-y-calidad/), en 2026 miles de vehículos reportaron daños atribuidos al combustible y el gobierno creó un fondo de compensación. No verifiqué cómo se reclama. Lo que la app sí aporta: **fecha, estación, litros, kilometraje y foto de la factura de cada carga**, que son los datos que ayudarían si alguna vez necesitas reclamar.

### 3.10 Datos

```
Vehicles          id, name, kind, fuelType (gasolina|diesel|gnv|bifuel), initialOdometerKm,
                  tankCapacityMl?, defaultSpaceId?, archived
FuelFills         id, vehicleId, date, odometerKm, volumeMl, fuelType, priceCentsPerUnit,
                  totalCents, fullTank, station?, transactionId, attachmentId?
OdometerReadings  id, vehicleId, date, odometerKm, source (fill|service|manual)
MaintenanceTasks  id, vehicleId, name, everyKm?, everyMonths?, lastDoneDate?, lastDoneKm?
ServiceRecords    id, vehicleId, taskId?, date, odometerKm, costCents, shop?, notes?,
                  transactionId, attachmentId?
VehicleDocuments  id, vehicleId, kind, dueDate, costCents?, remindDays (30,7,1), notes?
```

El kilometraje actual de un vehículo se **calcula** desde las lecturas, no se guarda aparte.

---

## 4. Cómo encajan con lo que ya existe

| Ya existe | Qué cambia |
|---|---|
| **Hoy** | Nuevas secciones solo si hay contenido: «Fiados por cerrar» y «Vence esta semana» (documentos del auto) |
| **Avisos de dinero** | Se suman cierres de fiado, vencimientos de documentos y servicios por hacer. El tope de 3 avisos por día y las prioridades siguen valiendo |
| **Dictado** | Dos frases nuevas: «fié 25 en la tienda de doña Rosa» y «cargué 100 de gasolina». Se agregan al analizador con sus pruebas |
| **Recibos por foto** | Se reutilizan para la libreta de la tienda, la factura de la carga y la del servicio |
| **Espacios** | Una carga o un fiado pertenece a un espacio (por ejemplo, combustible de viajes de «Fortis») |
| **Presupuestos** | Combustible, Mantenimiento y Fiados cuentan según 2.5 |
| **Narrador** | Frases nuevas (sección 6), con las mismas reglas: máximo 3, solo con datos reales, sin juicios |
| **Respaldo y CSV** | Las tablas nuevas entran al respaldo. El CSV suma «fiados» y «cargas» |
| **Módulos** | Ajustes → Módulos permite esconder Libreta o Garaje; escondido, no se ve nada ni se mandan avisos |

---

## 5. Hoja de ruta y orden

| Versión | Contenido | Esquema | Riesgo |
|---|---|---|---|
| **2.0** | Grupos por archivo (experimental; ya en `feature/2.0`) | **11** | Alto |
| **1.11** | **Libreta**: Listas, Fiados (regla contable 2.5), «Terminé la compra» | **12** | Medio-alto |
| **1.12** | **Garaje, parte 1**: vehículos, cargas (gasolina/diésel/GNV), consumo, pantalla | **13** | Medio |
| **1.13** | **Garaje, parte 2**: mantenimiento y documentos con avisos | **14** | Bajo-medio |

Cada versión se prueba en tu Poco antes de la siguiente, como las anteriores.

**Un aviso de orden:** antes de empezar esto conviene tener cerrada la prueba en teléfono de la 1.10.1 (restauración en limpio, captura, avisos de noche). Estas dos funciones se apoyan en el mismo respaldo, avisos y dictado; si algo de ahí falla, se arrastra.

---

## 6. Textos listos para pegar

| Dónde | Texto |
|---|---|
| Libreta, vacía | Anota lo que vas a comprar o lo que te fían. Toca + para empezar. |
| Lista nueva | Lista sin nombre |
| Terminé la compra | ¿Cómo la pagaste? |
| Estimado vs real | Estimaste Bs {a} y pagaste Bs {b}. |
| Fiado, cargo | Anotar fiado |
| Fiado, saldo | Debes Bs {monto} |
| Fiado, aviso 1 día antes | Mañana cierras en {lugar}: debes Bs {monto} |
| Fiado, tope 80 % | Llevas el 80 % de tu tope en {lugar}. Quedan Bs {monto} |
| Fiado, cuadrar | Tú anotaste Bs {a}, la tienda cobra Bs {b}. Diferencia: Bs {d}. |
| Fiado pendiente (Resumen) | Fiado pendiente: Bs {monto} |
| Garaje, vacío | Agrega tu vehículo para llevar su combustible y mantenimiento. |
| Falta dato de consumo | Necesito una carga más con tanque lleno para calcular el rendimiento. |
| Consumo raro | Este tanque rindió {x} km/L, muy distinto a tu promedio. ¿Olvidaste registrar una carga? |
| Kilometraje menor | El kilometraje es menor que el anterior ({km} km). Revísalo. |
| Rendimiento | Este tanque rindió {x} km/L. Tu promedio es {y}. |
| Costo por km | En {mes} gastaste Bs {m} en combustible: Bs {c} por kilómetro. |
| Servicio próximo | Cambio de aceite: faltan {km} km (unas {n} semanas a tu ritmo). |
| Documento por vencer | {Documento} vence en {n} días. |
| Intervalos | Valores de referencia. Revisa el manual de tu vehículo. |

---

## 7. Lo que NO se hace (a propósito)

- **No se conecta a ningún sensor, GPS ni app de seguimiento.** Todo es lo que tú escribes, y es por eso que funciona sin permisos nuevos ni internet.
- **No se traen precios del combustible de internet.** Cambian y no hay fuente verificada.
- **No hay «Me deben» ni fiados con terceros en la primera versión.**
- **No se hacen listas colaborativas ni sincronizadas** (eso es la 2.0).
- **No se calcula depreciación ni valor del auto.**
- **No se garantiza ningún calendario legal.** Los vencimientos los escribes tú.

---

## 8. Decisiones que quedan en tus manos

1. **Vehículos:** auto y moto (varios). **Aprobado.**
2. **Combustible:** gasolina, diésel y GNV (unidad m³). Bicombustible queda para después. **Aprobado.**
3. **Regla contable 2.5:** gasto al fiar; el pago no duplica. **Aprobado** (obligatorio).
4. **«Me deben»:** después. **Aprobado.**
5. **Rendimiento por defecto:** km/L (GNV: km/m³); interruptor a L/100 km. **Aprobado.**
6. **Navegación:** Mi cuenta + tarjetas en Hoy; no en la barra inferior. **Aprobado.**

---

## 9. Lo verificado y lo que no

**Verificado en fuentes públicas**
- El diésel en Bolivia cambió varias veces en noviembre de 2026: Bs 17,95 → 20,57 (24 nov) → 18,86 (30 nov), con base en el D.S. 5716 y el mercado ([eju.tv](https://eju.tv/?p=5160431)).
- En julio de 2026 había un congelamiento de precios (gasolina Bs 6,96, diésel Bs 9,80), problemas de abastecimiento y daños atribuidos a la calidad de la gasolina, con un fondo de compensación ([Infobae](https://www.infobae.com/america/2026/07/13/bolivia-congela-el-precio-del-combustible-por-seis-meses-en-medio-de-la-crisis-de-abastecimiento-y-calidad/)). Esos precios de julio ya no tienen por qué ser los de hoy: el diésel cambió después.
- La inspección técnica vehicular y el SOAT vencían el 31 de diciembre de 2025, con controles de la Policía desde enero de 2026 ([eju.tv](https://eju.tv/2025/12/este-31-de-diciembre-concluye-el-plazo-para-realizar-la-inspeccion-tecnica-vehicular-y-adquirir-el-soat/)).

**No verificado**
- Precio actual de la gasolina y del GNV.
- Periodicidad de la inspección técnica, vigencia de la «roseta», impuesto municipal del vehículo y cómo se reclama una compensación por combustible dañino.
- Que el fiado por «libreta» funcione así en las tiendas de tu zona (el diseño asume una cuenta con cierre mensual; si tus tiendas cobran por semana, el día de cierre debe admitirlo).
- Intervalos de mantenimiento: son referencias, no normas.
- Todo es diseño: no hay código ni se ha probado nada.

---

## 10. Siguiente paso

Si apruebas el diseño (o lo ajustas con las decisiones de la sección 8), el siguiente entregable es la **especificación para Cursor**, con tablas completas, pruebas obligatorias (la del 2.5 primero), criterios de aceptación y un prompt por versión, igual que en las fases anteriores. Si prefieres verlo antes, puedo armar los mockups de «Fiado», «Cargar combustible» y el panel del Garaje.
