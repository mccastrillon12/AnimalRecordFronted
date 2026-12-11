# Migración de iOS a UIScene

## Alcance y dependencias

El registro de Animal Record 1.0.1 (2), del 11 de diciembre de 2026,
mostró un cierre de UIKit en
`___UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption_block_invoke`.
Se adopta UIScene manteniendo iOS mínimo 16, las orientaciones, identificadores,
entitlements, App Group, esquemas URL, Firebase y CocoaPods existentes.

Flutter de referencia: **3.41.9**, fijado en `.fvmrc`. `pubspec.yaml` rechaza
SDK anteriores a esa versión. El SDK de desarrollo anterior no se reemplazó:
la copia local de validación está en `.tooling/flutter`, excluida de Git y del
analizador. En Windows se usa `.tooling/flutter/bin/flutter.bat`; con FVM,
`fvm flutter`. `.fvmrc` no cambia por sí solo el SDK seleccionado en Codemagic.

No se actualizaron los plugins funcionales. El SDK obliga a cambiar cuatro
dependencias transitivas: characters 1.4.1, material_color_utilities 0.13.0,
matcher 0.12.19 y test_api 0.7.10. No se ejecutó `pub upgrade` en la aplicación.
Los valores Android de compileSdk (36), targetSdk (36), minSdk (24) y NDK
(28.2.13676358) coinciden entre los SDK 3.38.7 y 3.41.9.

## Comportamiento nativo

- AppDelegate registra plugins y canales mediante FlutterImplicitEngineDelegate.
- SceneDelegate recibe activación, URLs y opciones de conexión en arranque frío.
- Los archivos conservan su cola persistente y el protocolo de confirmación Dart.
- MSAL conserva su callback y los plugins reciben las URLs restantes mediante
  FlutterSceneDelegate. Se llama a super para conservar el reenvío de eventos.
- app_links 6.4.1 implementa open/continue, pero no consume opciones de arranque:
  las URLs y actividades iniciales se reenvían después de conectar la escena.
- Los diálogos usan la ventana de la escena en primer plano. No se habilitan
  ventanas múltiples ni se cambian las rutas Dart.

## Codemagic y validación de iOS pendiente

En el workflow existente seleccionar explícitamente Flutter **3.41.9**. No usar
una selección flotante de stable/latest durante esta validación. Conservar las
opciones de firma, CocoaPods, exportación y variables del workflow existente.
No hay configuración de Codemagic versionada en este repositorio, por lo que
esa selección debe hacerse en el servicio.

En macOS, registrar `flutter --version` y `xcodebuild -version`, ejecutar:

```sh
flutter pub get --enforce-lockfile
flutter build ios --release --no-codesign --no-pub
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner \
  -destination 'platform=iOS Simulator,id=SIMULATOR_UDID' test
```

Sustituir SIMULATOR_UDID por un simulador disponible. Ejecutar la prueba alojada
RunnerTests en iOS 27 y en una versión anterior soportada. La compilación sin
firma no produce por sí sola un IPA instalable: usar después la exportación
firmada habitual del workflow. El build de referencia se incrementó a 3;
si Codemagic sobrescribe el número, usar uno superior al último distribuido.

Antes de distribuir, probar en el iPhone afectado con iOS 27.0.1 y en el iPhone
11 con iOS 18.7.8, además de Android:

| Flujo | Comprobación |
| --- | --- |
| Arranque | Instalación limpia y actualización conservando sesión; cierre y reapertura |
| Autenticación | Correo, Google, Microsoft con/sin broker, Apple, Face ID y cancelación |
| Enlaces | Recuperación de contraseña y PIN con app cerrada, abierta y en segundo plano |
| Archivos | Compartir imágenes/PDF desde otra app, abrir desde Archivos, sin duplicados |
| Descargas | Fotos con permiso concedido/denegado, guardar/cancelar en Archivos, XLSX |
| Notificaciones | Primer permiso, recepción en primer plano y apertura desde app cerrada |
| Datos | Sesión y datos existentes conservados al instalar encima |

Windows no permite compilar UIKit/Swift ni demostrar el resultado en iPhone.
Las pruebas Dart no sustituyen estas comprobaciones. No publicar hasta completar
las validaciones nativas y revisar cualquier diferencia frente a la línea base.

Referencia: https://docs.flutter.dev/release/breaking-changes/uiscenedelegate

## Resultados locales

- Android: `flutter build apk --debug --no-pub` completó correctamente. Artefacto:
  `build/app/outputs/flutter-apk/app-debug.apk`. No se probó en dispositivo Android.
- Dependencias: `flutter pub get --enforce-lockfile` completó correctamente.
- Suite completa original con Flutter 3.38.7: 541 aprobadas y 28 fallos.
- Suite completa final con Flutter 3.41.9: 541 aprobadas y los mismos 28 fallos,
  comprobados por nombre. Ningún fallo adicional en la comparación final.
- Genealogía/detalle: 114 pruebas aprobadas. Flutter 3.41 cambia `byTooltip`
  para buscar RawTooltip; la pantalla ya ocultaba los tooltips mediante
  TooltipVisibility. Se adaptaron los localizadores de pruebas para consultar
  el Tooltip configurado, sin cambiar pantallas ni ocultar expectativas.
- Análisis estático final: 71 diagnósticos, incluidos 19 errores en pruebas de
  transferencias que usan APIs antiguas. La suite original también tiene errores
  de compilación en esas pruebas. No se alteró ese comportamiento ajeno al alcance.
- XML del plist, vinculación de SceneDelegate en Xcode y `git diff --check`:
  correctos. Estos controles no equivalen a compilar Swift.
- RunnerTests: prueba alojada de escena/FlutterViewController agregada;
  pendiente de ejecutar en macOS. No se generó ni publicó un IPA.

Los logs locales quedan en `.tooling/`: `tests-final.log`, `baseline-tests.log`,
`genealogy-regression.log`, `analyze-final.log`, `android-build.log` y
`lock-validation.log`. No contienen los archivos de configuración de entorno.
