# Bitácora

App Android **offline** de finanzas personales (Bs/USD), agenda con alarmas y
notas de voz. Los datos quedan cifrados en el teléfono (SQLCipher). Internet se
usa solo para el botón «Consultar BCB».

Lee `AGENTS.md` (reglas de código), `docs/BITACORA_SPEC.md` (hoja de ruta) y
`CHANGELOG.md` (qué cambió en cada versión).

## Compilar

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
# más liviano: un APK por arquitectura (el Poco usa arm64-v8a)
flutter build apk --release --split-per-abi
# el APK de arm64-v8a queda en build/app/outputs/flutter-apk/
```

## Firma

El build release **falla a propósito** si falta la firma (nunca firma con la
llave de debug).

1. Crea o copia tu llave `android/upload-keystore.jks`.
2. Copia `android/key.properties.example` → `android/key.properties` y completa
   `storePassword`, `keyPassword`, `keyAlias` y `storeFile`.
3. Ambos archivos están fuera de git (`.gitignore`). **Guarda una copia de los
   dos y de las contraseñas fuera de la computadora.** Si pierdes la llave no
   podrás instalar una versión nueva encima de la que tienes: tendrías que
   desinstalar (y se pierden los datos que no tengan respaldo).

## Respaldo

Exporta desde **Mi cuenta → Respaldo**. Guarda el archivo en un lugar privado y
anota el código de recuperación en papel. Al restaurar, la app valida la versión
del esquema: rechaza un respaldo de una app más nueva y migra los de esquemas
anteriores (probados del 5 al 9).

## Pruebas

- Automáticas: `flutter test` (incluye migraciones del esquema 5 al 10, la
  restauración de respaldos viejos, pruebas de rendimiento con 20.000
  movimientos, la captura de pagos con las muestras de `test/fixtures/notifications/`
  y el contraste de colores del tema).
- En teléfono: `docs/PRUEBAS_MANUALES.md`, con formato para pasar resultados.

## Estado

Versión actual: ver `pubspec.yaml`. Avance y decisiones: `docs/PROGRESO.md`.
Informe del cierre: `docs/INFORME_FINAL.md`. Última versión (1.10, candidata de uso diario):
`docs/INFORME_1_10.md`.
