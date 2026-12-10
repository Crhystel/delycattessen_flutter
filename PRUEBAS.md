# Cómo repetir las pruebas de la app Flutter

Desde la carpeta del proyecto (Flutter 3.44.8):

```powershell
flutter pub get
flutter analyze
flutter test
flutter test --coverage
```

`flutter test --coverage` deja `coverage/lcov.info`. Para sacar el porcentaje de líneas:

```powershell
$lf = 0; $lh = 0
Get-Content coverage/lcov.info | ForEach-Object {
  if ($_ -like 'LF:*') { $lf += [int]$_.Substring(3) }
  if ($_ -like 'LH:*') { $lh += [int]$_.Substring(3) }
}
"{0:N1}% ({1}/{2})" -f ($lh * 100 / $lf), $lh, $lf
```

Un archivo o carpeta:

```powershell
flutter test test/core/layout/device_matrix_test.dart
flutter test test/features/wallet
```

Con cobertura la suite completa tarda unos 10 minutos en un equipo de escritorio común.

## Qué cubre

| Área | Dónde |
|---|---|
| Servicios y lógica por feature (recargas y pasarelas, POS y carrito, sesión, alérgenos, control parental) | `test/features/**`, `test/core/**` |
| Pantallas y widgets (widget tests) | `test/features/**` |
| Compatibilidad multipantalla (RNF-02): sin desbordes en 7 tamaños de pantalla (teléfono pequeño, estándar, grande, tablet vertical y horizontal, teléfono horizontal) y con escalas de texto 1.0, 1.3 y 2.0, para padre, estudiante, docente y caja | `test/support/device_matrix.dart`, `test/core/layout/device_matrix_test.dart`, `test/core/widgets/layout_overflow_test.dart` |
| Foto de estudiantes autenticada: la cabecera `Authorization` solo se envía a las URL de foto del backend, nunca a imágenes públicas ni de terceros, y el caché no guarda el token | `test/core/network/image_auth_headers_test.dart`, `test/core/widgets/app_network_image_test.dart` |
| Regresión de correcciones (el hash del commit está en un comentario del caso) | `176faeb`, `e4022d4`, `ff38dec`, `e7271d5`, `ba2f13a`, `661554c`, `41827f1`, `cebc9f0` en `test/core/session/`, `test/features/auth/`, `test/features/menu/`, `test/features/wallet/`, `test/features/pos/` |

## Dispositivos físicos (RNF-02, evidencia manual)

Los widget tests no reemplazan un teléfono Android 10 o superior. Para la evidencia con al menos dos dispositivos:

1. Instalar el APK (artefacto `delycattessen-apk` de la corrida de CI, o `flutter build apk --release --dart-define-from-file=env.json`).
2. En cada dispositivo anotar: modelo, versión de Android y tamaño de pantalla.
3. Recorrer como padre (inicio, hijos, recarga, carrito, perfil), como estudiante o docente (inicio y QR) y como caja (identificación y cobro); marcar si hay solapamientos o funciones que no se pueden usar.
4. Guardar capturas de cada pantalla.

## CI

`.github/workflows/ci.yml`: en cada pull request y push corren análisis y tests con cobertura (resumen en la corrida y artefacto `coverage-lcov` durante 3 días); el APK solo se construye en push a `develop` o `main`, con una etiqueta `v*` o a mano. También corren análisis y tests cada noche a las 07:00 UTC.
