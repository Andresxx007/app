# Especificación 1.13 — Garaje parte 2 (Cursor)

Diseño en `docs/BITACORA_LIBRETA_Y_GARAJE.md` §§ 3.6–3.7.
Rama actual → entrega **1.13** (esquema **14**).

## Objetivo

Mantenimiento por vehículo + documentos con vencimiento + avisos (Hoy y tope diario de dinero).
Combustible ya está en 1.12. Bicombustible y foto de factura quedan fuera si no caben.

## Esquema 14

```
MaintenanceTasks  id, vehicleId, name, everyKm?, everyMonths?,
                  lastDoneDate?, lastDoneKm?, sortOrder, archived
ServiceRecords    id, vehicleId, taskId?, date, odometerKm, costCents,
                  shop?, notes?, transactionId?, spaceId?
VehicleDocuments  id, vehicleId, kind (soat|inspeccion|impuesto|licencia|seguro|otro),
                  title?, dueDate, costCents?, remindDays (texto «30,7,1»),
                  notes?, archived
```

`OdometerReadings.source` admite `service` además de `fill` | `manual`.

Al registrar un servicio: gasto en «Mantenimiento del auto», lectura de km y
actualiza `lastDone*` de la tarea.
Al pagar/renovar un documento: gasto en «Documentos del auto» y pide nueva fecha.

## Pantallas

- Detalle vehículo: secciones Mantenimiento y Documentos
- Alta/edición de tarea; registrar servicio (monto, km, taller, cuenta)
- Alta/edición de documento; renovar (nuevo vencimiento + costo opcional)

## Avisos

- Documentos: según `remindDays` (defecto 30, 7, 1) a la hora de avisos de dinero
- Servicios: cuando falten ≤500 km o ≤14 días (estimado por ritmo), aviso 1 día
- Hoy: «Vence esta semana» (documentos) si el módulo Garaje está activo
- Respetan tope de 3 avisos/día y módulo apagado

## Criterios

- Migración 13→14 + test
- Servicio crea gasto + reinicia tarea
- analyze + tests verdes; APK `--split-per-abi` (versionCode +2000)
