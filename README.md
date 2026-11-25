# Bitácora

App Android **offline** de finanzas (Bs/USD), agenda con alarmas y notas de voz.

Lee `AGENTS.md` (reglas de código) y `REVISION_BITACORA.md` (plan de mejoras).

## Compilar

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Firma release: copia `android/key.properties.example` → `android/key.properties` y apunta a tu `.jks`. Sin eso, el build release **falla a propósito** (no firma con debug).

## Respaldo

Exporta desde **Mi cuenta → Respaldo**. Guarda el archivo en un lugar privado. Al restaurar, la app valida la versión del esquema.

## Estado

Versión actual: ver `pubspec.yaml`. Hallazgos y tareas priorizadas en `REVISION_BITACORA.md`.
