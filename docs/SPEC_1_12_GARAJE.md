# Especificación 1.12 — Garaje parte 1 (Cursor)

Aprobada con el diseño de `docs/BITACORA_LIBRETA_Y_GARAJE.md`.
Rama: `feature/1.11` → entrega como **1.12** (esquema **13**).

## Objetivo

Vehículos + cargar combustible (gasolina, diésel, GNV) + consumo básico y costo por km.
Mantenimiento y documentos = **1.13**.

## Combustible (aprobado)

| Tipo | Unidad de volumen |
|---|---|
| gasolina | litro (guardado en mililitros) |
| diesel | litro (mililitros) |
| gnv | m³ (guardado ×1000: 1 m³ = 1000) |

Bicombustible: fuera de 1.12.

## Esquema 13

```
Vehicles   id, name, kind (auto|camioneta|moto|otro), fuelType (gasolina|diesel|gnv),
           initialOdometerKm, tankCapacityMl?, defaultSpaceId?, archived
FuelFills  id, vehicleId, date, odometerKm, volumeMilli, fuelType, priceCentsPerUnit,
           totalCents, fullTank, station?, transactionId?, spaceId?
OdometerReadings id, vehicleId, date, odometerKm, source (fill|manual)
```

Al guardar una carga: gasto en categoría «Combustible» (se crea en la migración si falta).

## Pantallas

- Mi cuenta → Garaje
- Lista de vehículos / alta
- Detalle: resumen del mes, [Cargar], historial
- Formulario carga: monto o volumen, precio/unidad, km, tanque lleno, cuenta

## Dictado

«cargué 100 de gasolina» → abre el formulario de carga con el monto.

## Criterios

- Migración 12→13 + test
- Carga crea gasto (centavos) y lectura de km
- Consumo solo con dos tanques llenos; si no, mensaje claro
- analyze + tests verdes; APK con `--split-per-abi` (versionCode +2000)
