# Especificación 1.11 — Libreta (Cursor)

Aprobada el 3/12/2026. Diseño en `docs/BITACORA_LIBRETA_Y_GARAJE.md`.
Rama: `feature/1.11` (desde `feature/2.0`, esquema 11 → **12**).

## Objetivo

Listas de compra + fiados con tiendas/personas, unidos al dinero de Bitácora.
Regla contable: **el gasto cuenta al fiar; el pago no lo duplica.**

## Fuera de alcance

«Me deben», sync 2.0, precios de internet, barra inferior nueva.

## Esquema 12

```
ShoppingLists   id, name, spaceId?, categoryId?, showPrices, isTemplate,
                status (open|done), createdAt
ListItems       id, listId, text, qty?, unit?, estPriceCents?, realPriceCents?,
                checked, sortOrder
OpenTabs        id, name, direction (owe|owed), closingDay (1–31; 0=último),
                limitCents?, currency, categoryId?, spaceId?, archived
TabEntries      id, tabId, kind (charge|payment), date, description, amountCents,
                categoryId?, transactionId?, attachmentId?
```

Saldo fiado = Σ charges − Σ payments (calculado). Montos en centavos.

## Contabilidad (obligatoria)

| Momento | Qué pasa |
|---|---|
| Cargo (fié) | Nace `TabEntry(charge)` + **gasto** en la categoría (misma fecha). `transactionId` apunta al gasto. |
| Pago | Nace `TabEntry(payment)` + movimiento que **baja el saldo de la cuenta** sin contarse otra vez como gasto de categoría (kind dedicado o flag). |
| Lista «la pagué» | Gasto normal. |
| Lista «me la fiaron» | Cargo de fiado (= gasto por la regla de arriba). |

**Prueba obligatoria:** fiar Bs 100 el día 5 (Comida) y pagar el 30 → gasto Comida del mes = 100 (no 200); saldo de cuenta −100 el 30.

Implementación: el cargo usa `kind = 'tab_charge'` en una cuenta interna `system_tab` (cuenta en gasto/reportes/presupuestos, **no** mueve saldo real); el pago usa `kind = 'tab_pay'` (baja el saldo de la cuenta elegida y **no** se vuelve a contar como gasto de categoría). Ambos quedan ligados por `TabEntries.transactionId`.

## Pantallas

- Mi cuenta → Libreta (`/cuenta/libreta`)
- Pestañas Listas | Fiados
- Detalle lista + Terminé la compra
- Detalle fiado + Fié / Pagar / Cuadrar
- Hoy: «Fiados por cerrar» si aplica
- Dictado: «fié 25 en la tienda de doña Rosa»

## Criterios

- [x] Migración 11→12 + test
- [x] Prueba día 5 / 30 (gasto 100, no 200)
- [x] Listas: casillas, precios opcionales, plantilla, compartir texto
- [x] Fiados: cargo, pago, saldo, tope, cierre, cuadrar
- [x] Terminé la compra (pagué / me fiaron)
- [x] analyze limpio, tests verdes
- [x] Textos en español de Bolivia; colores solo tokens

## Orden de construcción

1. Tablas + migración  
2. Regla contable + prueba 5/30  
3. Repositorios  
4. Pantallas  
5. Hoy + dictado  
6. Cierre (CHANGELOG, PROGRESO, versión)
