# Etapa 0 · Setup y PoC del reproductor

[← Índice](README.md)

**Meta:** dejar el proyecto listo y **probar el mayor riesgo técnico** (spec §13): que el player embebido de YouTube funcione dentro de la app. **No se avanza a la Etapa 3 sin cerrar F0.4.**

---

## F0.1 · Higiene del repo

**Objetivo:** control de versiones y protección de secretos desde el primer commit.
**Depende de:** —

**Tareas**
- [x] `git init` y primer commit del scaffold.
- [x] `.gitignore`: agregar `env/*.json` salvo `!env/example.json`, `android/key.properties`, `*.jks`, `*.keystore`, `supabase/.temp/`, `supabase/.branches/`, `.env*`.
- [x] Crear `env/example.json` con las claves `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `GOOGLE_WEB_CLIENT_ID` e `INVITE_BASE_URL`, con valores ficticios.
- [x] Definir el ID definitivo de la app (ej. `com.<tuorg>.ytjam`) y reemplazar `com.example.yt_jam` en `android/app/build.gradle.kts` (`namespace` y `applicationId`), en la carpeta de `MainActivity.kt` y en `PRODUCT_BUNDLE_IDENTIFIER` de iOS (`com.example.ytJam`).
- [x] Nombre visible de la app: `android:label` en `AndroidManifest.xml` y `CFBundleDisplayName` en `ios/Runner/Info.plist`.
- [x] Actualizar el `README.md` del proyecto: apuntar a `docs/plan/README.md` y describir el nuevo estado.

**Criterios de aceptación**
- [x] `git status` limpio tras el commit; `git check-ignore env/dev.json` confirma que está ignorado.
- [x] `flutter run` levanta la app en Android con el nuevo applicationId.

> ⚠️ El applicationId y el SHA-1 del keystore se registran en Google Cloud (F0.6). Si se cambia el applicationId después, hay que rehacer los client IDs de OAuth. Hay que fijarlo **aquí**.

---

## F0.2 · Estructura base

**Objetivo:** esqueleto de la arquitectura (ver [00-arquitectura.md](00-arquitectura.md)) sin lógica de negocio.
**Depende de:** F0.1

**Tareas**
- [x] `flutter pub add flutter_riverpod riverpod_annotation go_router` y `flutter pub add -d build_runner riverpod_generator mocktail`.
- [ ] ⛔ Habilitar `riverpod_lint`: **pospuesto**. A 2026-09-28 no es compatible con `flutter_riverpod ^3.4` + `riverpod_annotation ^4` (conflicto de versión de `analyzer`). Reintentar cuando salga una versión compatible.
- [x] Crear `lib/core/{config,router,theme,utils,widgets}` y `lib/features/`.
- [x] `lib/core/config/env.dart`: lee con `String.fromEnvironment` y falla temprano si falta una clave.
- [x] `lib/app.dart` con `MaterialApp.router`; `lib/main.dart` con `ProviderScope`.
- [x] `lib/core/router/app_router.dart` con rutas placeholder: `/login`, `/`, `/create`, `/jam/:id`, `/jam/:id/invite`, `/jam/:id/search`, `/jam/:id/history`, `/join`, `/j/:code`.
- [x] `lib/core/theme/app_theme.dart` (Material 3, claro y oscuro).
- [x] Borrar el contador demo (`MyApp`/`MyHomePage`) y reemplazar `test/widget_test.dart` por un smoke test que monta la app con providers sobreescritos.

**Criterios de aceptación**
- [x] `flutter analyze` sin issues; `flutter test` en verde.
- [x] Se navega entre las pantallas placeholder.

---

## F0.3 · PoC del player en Android

**Objetivo:** demostrar que `youtube_player_iframe` puede hacer todo lo que la JAM necesita.
**Depende de:** F0.2

**Tareas**
- [ ] `flutter pub add youtube_player_iframe`.
- [ ] Pantalla oculta `/dev/player` (solo en debug) con `YoutubePlayer` + una lista fija de 3 o 4 videoIds de música.
- [ ] Parámetros: `showControls: true`, `showFullscreenButton: true`, `origin` configurado (ej. `https://www.youtube-nocookie.com` o el dominio de F1.8) según la documentación del paquete.
- [ ] Botones propios **fuera** del área del player: load, play, pause, seek ±10 s, seek a una posición, siguiente.
- [ ] Escuchar `playerState` (unstarted, ended, playing, paused, buffering, cued) y `currentTime`, y mostrarlos en pantalla.
- [ ] Al llegar a `ended`, cargar automáticamente el siguiente video de la lista.
- [ ] Cargar un video en una posición inicial (`startSeconds`), que simula el join-in-progress.
- [ ] Probar un video no embebible y capturar el error 101/150.
- [ ] El player mide al menos 200×200 dp y nada se superpone (spec §13).

**Criterios de aceptación**
- [ ] En el emulador y en un Android físico: load, play, pause, seek, detección de `ended`, auto-siguiente y arranque en una posición funcionan.
- [ ] El error de embed se detecta y se muestra sin crashear.

---

## F0.4 · Validación del PoC en un dispositivo real con Premium

**Objetivo:** conocer los límites reales antes de construir la reproducción compartida (spec §12.9 y §13).
**Depende de:** F0.3

**Tareas** (en un Android físico, con la sesión de YouTube Premium iniciada en el dispositivo y probando también sin ella)
- [ ] ¿El autoplay funciona después del primer toque? ¿Y al cambiar de canción automáticamente?
- [ ] ¿`loadVideoById` con `startSeconds` arranca solo o requiere un toque?
- [ ] ¿Qué pasa con la pantalla bloqueada? ¿Sigue el audio?
- [ ] ¿Qué pasa en segundo plano (otra app abierta)?
- [ ] ¿Aparecen anuncios? ¿El WebView reconoce la sesión Premium? Se espera que **no** comparta la sesión con la app oficial.
- [ ] Latencia típica entre `seekTo` y el audio efectivo (para fijar el umbral de drift).
- [ ] Consumo de batería o datos aproximado en 30 min.
- [ ] Anotar los resultados en [90-riesgos-y-decisiones-abiertas.md](90-riesgos-y-decisiones-abiertas.md) § Resultados del PoC.
- [ ] **Decisión documentada:** ¿el MVP promete reproducción en segundo plano? Por defecto: **no**, la app debe quedar en primer plano con la pantalla encendida (se agrega un wakelock en F3.5 si hace falta: `wakelock_plus`, gratis).

**Criterios de aceptación**
- [ ] La tabla de resultados del PoC está completa y la decisión de segundo plano está escrita.
- [ ] Umbral de drift inicial confirmado o ajustado en [02-sincronizacion.md](02-sincronizacion.md).

---

## F0.5 · Proyecto Supabase

**Objetivo:** backend local reproducible y un proyecto cloud de desarrollo (gratis).
**Depende de:** F0.1

**Tareas**
- [x] Instalar Docker y Supabase CLI; `supabase init` en la raíz (crea `supabase/`).
- [x] `supabase start` en local; guardar la URL y la publishable key locales en `env/dev.json`. En un dispositivo físico: `adb reverse tcp:54321 tcp:54321` (en debug se permite HTTP sin cifrar).
- [x] Crear el proyecto cloud en el **Free plan** (región cercana, ej. `sa-east-1`) y hacer `supabase link`.
- [x] Crear `env/cloud-dev.json` (ignorado) con la URL y la publishable key del proyecto cloud.
- [x] `flutter pub add supabase_flutter`; `Supabase.initialize` en `main.dart` con `Env`; provider `supabaseClientProvider`.
- [x] Migración inicial (`supabase migration new init`) con la RPC `server_now` (chequeo de conexión) para validar el flujo `supabase db push`.
- [x] Documentar en el README del proyecto: `supabase start`, `supabase db reset`, `supabase db push`, `supabase functions serve`.

**Criterios de aceptación**
- [x] La app se conecta al Supabase local y al cloud sin errores (log de la sesión anónima o de un `select 1` por RPC de prueba).
- [x] `supabase db reset` recrea la base desde las migraciones.

> Nota: los proyectos Free se pausan tras 7 días sin actividad. Si se pausan, se reactivan desde el dashboard.

---

## F0.6 · Google Cloud: OAuth + YouTube Data API

**Objetivo:** credenciales de Google listas, sin cuenta de facturación.
**Depende de:** F0.1 (applicationId definitivo)

**Tareas**
- [ ] Crear el proyecto en Google Cloud Console (exclusivo para la app). No vincular facturación.
- [ ] *OAuth consent screen*: tipo External, modo **Testing**, scopes `openid`, `email` y `profile`; agregar como test users las cuentas del equipo (máximo 100).
- [ ] Client ID de tipo **Web application**: es el que valida Supabase y el `serverClientId` de `google_sign_in`.
- [ ] Client ID de tipo **Android**: package name + SHA-1 **debug** (`./gradlew signingReport` o `keytool -list -v -keystore ~/.android/debug.keystore`). El SHA-1 de release se agrega en F4.8.
- [ ] En Supabase → Auth → Providers → Google: habilitar y cargar el Web client ID (y su secret, **solo en el dashboard de Supabase**). Activar "Skip nonce check" solo si la documentación vigente del flujo nativo lo exige.
- [ ] Habilitar **YouTube Data API v3**.
- [ ] Crear una API key **restringida a YouTube Data API v3** y guardarla con `supabase secrets set YOUTUBE_API_KEY=…` (y en `supabase/functions/.env` local, ignorado). Nunca en la app.
- [ ] Revisar la cuota en *APIs & Services → Quotas* (10.000/día).

**Criterios de aceptación**
- [ ] Checklist de credenciales completo, con los IDs anotados en `env/dev.json` (no versionado).
- [ ] Un `curl` de prueba a `search.list` con la key desde la terminal responde 200. La key no se pega en ningún archivo versionado ni en chats.
