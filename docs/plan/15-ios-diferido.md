# iOS · Tareas diferidas

[← Índice](README.md)

No hay Mac disponible. El código de Flutter es multiplataforma, pero **compilar, firmar y probar en iOS requiere Xcode (macOS)**. Se agrupa aquí todo lo específico de iOS para retomarlo en bloque.

## Rutas posibles

| Ruta | Costo | Qué permite | Límite |
|---|---|---|---|
| **A. Codemagic Free** (CI macOS) | $0 (500 min/mes en macOS M2) | Compilar iOS, correr tests y **probar en el simulador** (en el mismo CI o bajando el `.app` a un Mac) | No instala en un iPhone real sin firma de Apple |
| **B. Mac + Apple ID gratis** ("Personal Team") | $0 (si se consigue un Mac prestado o propio) | Instalar en **tu** iPhone desde Xcode | El perfil expira cada 7 días; máximo 3 apps; **sin Associated Domains** (no hay Universal Links); no hay TestFlight |
| **C. 💲 Apple Developer Program** | USD 99/año | TestFlight, App Store, Universal Links, distribución a testers | Pago anual |

El plan asume **A** ahora, **B** si aparece un Mac y **C** solo si se decide pagar.

---

## FI.1 · Build de iOS en CI gratis (Codemagic)

**Depende de:** F0.2

- [ ] Conectar el repo a Codemagic (plan gratuito personal).
- [ ] `codemagic.yaml`: `flutter analyze`, `flutter test` y `flutter build ios --simulator --no-codesign` con `--dart-define-from-file` desde variables de entorno de Codemagic (sin secretos en el repo; la anon key de Supabase y los client IDs son públicos, pero igual van como variables).
- [ ] Revisar que el `Podfile` tenga `platform :ios` con la mínima que exigen `mobile_scanner` y `google_sign_in`.
- [ ] Integrar `youtube_player` 4.0.3 con Swift Package Manager, que el paquete exige en iOS. [Documentación del paquete](https://pub.dev/packages/youtube_player/versions/4.0.3)

**Criterios:** [ ] El pipeline compila iOS en verde sin gastar más de ~15 min por build.

## FI.2 · Google Sign-In en iOS

**Depende de:** F1.1

- [ ] Crear el client ID de **iOS** en Google Cloud (bundle ID definitivo de F0.1).
- [ ] `Info.plist`: `GIDClientID` y `CFBundleURLTypes` con el *reversed client ID*.
- [ ] Agregar el iOS client ID a la lista de client IDs autorizados del proveedor Google en Supabase.

**Criterios:** [ ] Login funciona en el simulador o en un dispositivo.

## FI.3 · Permisos y configuración de `Info.plist`

**Depende de:** F1.6

- [ ] `NSCameraUsageDescription` (escáner de QR).
- [ ] `CFBundleURLTypes` con el scheme `ytjam` (deep link gratis, FI.5).
- [ ] `LSApplicationQueriesSchemes` si hace falta para compartir.
- [ ] Revisar que `UIBackgroundModes` respete [R1](90-riesgos-y-decisiones-abiertas.md#riesgos).

## FI.4 · PoC del player en WKWebView

**Depende de:** F0.3, FI.1

- [ ] Repetir todas las pruebas de F0.3 y F0.4 en iOS (primero en simulador; en un dispositivo real con la ruta B o C).
- [ ] Validar el adaptador de YouTube detrás del mismo [`PlayerPort`](13-etapa-3-reproduccion.md#f33--playbacksynccontroller) y su carga a partir de las referencias de la cola.
- [ ] Verificar autoplay (`allowsInlineMediaPlayback` y reproducción inline) y comprobar [R1](90-riesgos-y-decisiones-abiertas.md#riesgos) al bloquear la pantalla y al cambiar de app.
- [ ] Si se prueba una distribución por TestFlight o App Store, verificar la reproducción en un iPhone físico. Hay un reporte de pantalla negra con `youtube_player` 4.0.3 en esos builds. [Issue #1192](https://github.com/sarbagyastha/youtube_player_flutter/issues/1192)
- [ ] Registrar los resultados en [90](90-riesgos-y-decisiones-abiertas.md) y ajustar [02](02-sincronizacion.md) si difiere de Android.

## FI.5 · Deep link en iOS (gratis: custom scheme)

**Depende de:** F1.8, FI.3

- [ ] La página de respaldo `web-links/j/index.html` intenta abrir `ytjam://j/<code>` con un botón (los custom schemes requieren un toque del usuario).
- [ ] go_router maneja `ytjam://j/:code` igual que `/j/:code`.
- [ ] El QR y el share mantienen el link HTTPS (funciona en ambas plataformas vía la página de respaldo).

**Criterios:** [ ] Desde WhatsApp en iOS: link → página → "Abrir en la app" → vista previa de la JAM.

## FI.6 · QA en iOS (criterios de la §15)

**Depende de:** FI.1–FI.5

- [ ] Ejecutar la matriz de 13 criterios de [F4.7](14-etapa-4-cierre-mvp.md#f47--qa-en-android-criterios-de-la-15) en iOS, incluida una JAM de YouTube con participantes en Android e iOS.

## FI.7 · 💲 Apple Developer: Universal Links + TestFlight (opcional, USD 99/año)

- [ ] Inscribirse en el Apple Developer Program.
- [ ] Capability *Associated Domains* (`applinks:<proyecto>.pages.dev`) + `web-links/.well-known/apple-app-site-association` con el Team ID y el bundle ID.
- [ ] Firma con Codemagic (integración con App Store Connect) → TestFlight.
- [ ] Publicación en App Store Connect (ficha, privacidad y revisión).
