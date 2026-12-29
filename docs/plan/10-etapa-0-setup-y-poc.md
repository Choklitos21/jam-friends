# Etapa 0 · Setup y PoC del reproductor

[← Índice](README.md)

**Meta:** dejar el proyecto listo y validar la reproducción en Android según [ADR-08](00-arquitectura.md#adr-08--una-canción-con-una-referencia-por-proveedor). La prioridad es [F0.7](#f07--poc-de-spotify-en-android).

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

**Estado:** 🟨 Aplazada. Se conservan los resultados del emulador.

**Objetivo:** validar en Android las operaciones del player embebido que necesita la JAM.
**Depende de:** F0.2

Se adoptó `youtube_player` 4.0.3, el sucesor del mismo autor de `youtube_player_iframe`, que quedó sin mantenimiento. El proyecto usa Dart `^3.14.0`, AGP `9.3.1` y Gradle `9.5.0`. [Documentación del paquete](https://pub.dev/packages/youtube_player/versions/4.0.3)

**Tareas**
- [x] Fijar `youtube_player` en `4.0.3` y `youtube_player_platform_interface` en `0.1.3`.
- [x] Pantalla `/dev/player` solo en debug con `YoutubePlayer` y cuatro videos de licencia abierta de la Blender Foundation.
- [x] Activar `showControls` y `showFullscreenButton`. En Android, el paquete deriva `origin` del identificador de la app.
- [x] Botones propios **fuera** del área del player para cargar, reproducir, pausar, saltar ±10 s, ir a una posición y avanzar al siguiente.
- [x] Mostrar `playerState` (unstarted, ended, playing, paused, buffering, cued), posición y duración.
- [x] Al llegar a `ended`, cargar automáticamente el siguiente video de la lista. El último termina sin reiniciar la lista.
- [x] Cargar un video en una posición inicial (`startSeconds`) para simular el join-in-progress.
- [ ] Probar un video real con la inserción desactivada y capturar el error 101/150.
- [x] El player mide al menos 200×200 dp y nada se superpone (spec §13).

**Criterios de aceptación**
- [ ] Carga, reproducción, pausa, saltos, detección de `ended`, avance automático y arranque en una posición. Emulador superado, Android físico pendiente.
- [ ] El error de inserción se muestra sin cerrar la pantalla. Se verificó la ruta de error con un ID inexistente. Falta probar un video real con la inserción desactivada.

### Resultados en el emulador

Android 17 (API 37), WebView 145, 2026-12-29.

| Resultado | Prueba |
|---|---|
| Superado | Cargar, reproducir, pausar, saltar ±10 s e ir a una posición. |
| Superado | Siguiente, también con doble pulsación. Un solo avance automático al final natural y fin de lista sin error. |
| Superado | Inicio en 300,5 s y recarga del mismo video. |
| Superado | El ID inexistente `AAAAAAAAAAA` mostró un error y permitió continuar. El paquete lo clasificó como `notEmbeddable` (101/150/152). |
| Superado | Pantalla completa, gesto atrás y giro. El video se pausa al pasar a segundo plano. |
| Superado | Abrir y cerrar rápidamente 5 veces. Abrir sin red mostró un aviso y se recuperó al reabrir con conexión. |
| Observación | Al saltar al final, un tick tardío sobrescribía la posición. Detectado en el emulador, corregido y reverificado en el emulador. |
| Observación | Si `startSeconds` supera la duración, YouTube empieza desde 0. La JAM deberá limitarlo a la duración al unirse a mitad de un video. |
| Observación | Si se pierde la red durante la carga, el estado queda en «Cargando datos» sin mostrar un error. Se observó durante unos 16 s. |
| Observación | El logo de YouTube abre su app. |
| No probado | Caída del render del WebView, bloqueo de autoplay, anuncios y Android físico. |

---

## F0.4 · Validación del PoC en un dispositivo real con Premium

**Estado:** ⬜ Aplazada hasta indicación del usuario.

**Objetivo:** conocer los límites reales antes de construir la reproducción compartida (spec §12.9 y §13).
**Depende de:** F0.3

**Tareas** (en un Android físico, con la sesión de YouTube Premium iniciada en el dispositivo y probando también sin ella)
- [ ] ¿El autoplay funciona después del primer toque? ¿Y al cambiar de canción automáticamente?
- [ ] ¿Cargar desde `startSeconds` arranca solo o requiere un toque?
- [ ] Verificar el cumplimiento de [R1](90-riesgos-y-decisiones-abiertas.md#riesgos) al bloquear la pantalla y al cambiar de app.
- [ ] ¿Aparecen anuncios? ¿El WebView reconoce la sesión Premium? Se espera que **no** comparta la sesión con la app oficial.
- [ ] Latencia típica entre `seekTo` y el audio efectivo (para fijar el umbral de drift).
- [ ] Consumo de batería o datos aproximado en 30 min.
- [ ] Anotar los resultados en [90-riesgos-y-decisiones-abiertas.md](90-riesgos-y-decisiones-abiertas.md) § Resultados del PoC.
- [ ] Registrar si hace falta mantener la pantalla encendida durante la reproducción en primer plano para F3.5.

**Criterios de aceptación**
- [ ] La tabla de resultados del PoC está completa e incluye la verificación de [R1](90-riesgos-y-decisiones-abiertas.md#riesgos).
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

---

## F0.7 · PoC de Spotify en Android

**Objetivo:** evaluar si App Remote y la Web API permiten controlar la reproducción y obtener los datos necesarios para sincronizar una sala solo de Spotify, de uso no comercial.
**Depende de:** F0.1, F0.2.

La prueba inicial usa el emulador Android con Play Store. El usuario instala la app oficial de Spotify e inicia sesión con su cuenta Premium.

**Tareas**
- [ ] El usuario registra la app en el panel de Spotify, obtiene el Client ID y registra `ytjam-spotify://callback`, el paquete `com.diegomorales.ytjam` y la huella SHA-1 de debug. El Client ID entra por `--dart-define-from-file`. El Client Secret nunca va en la app. [Registro de la app](https://developer.spotify.com/personal/documentation/android/tutorials/getting-started)
  Para probar con el Client ID registrado, compilar con `flutter build apk --debug --dart-define-from-file=env/example.json --dart-define-from-file=env/dev.json`. El segundo archivo aporta el Client ID local.
- [ ] Evaluar `spotify_sdk` `4.5.0` como candidato comunitario Apache-2.0 que envuelve App Remote. Verificar que compila con el proyecto y registrar los artefactos, versiones y orígenes que descarga el build, incluido el AAR de App Remote que documenta el paquete. [Paquete en pub.dev](https://pub.dev/packages/spotify_sdk)
  JitPack se habilita temporalmente solo para `com.github.stuhlmeier:kotlin-events:v2.0`. Retirar el repositorio al actualizar a `spotify_sdk` `5.0.0`, que elimina esa dependencia. [Cambio en spotify_sdk](https://github.com/brim-borium/spotify_sdk/pull/351)
  - SHA-256 verificado del AAR App Remote `0.8.0` de GitHub Releases: `b5a6dd880eaf01f63a871cba9ef7af77c341f8a94ffc8fdf2e9021f9a9d4c198`.
  - SHA-256 verificado del JAR `kotlin-events:v2.0` de JitPack (10 031 bytes): `2aa92d36de6ac488befef1619587a6db66224c2d0b8983dea845b148a30cb639`.
  - SHA-256 verificado del POM de JitPack: `a6aa9ca0b6440c40fea9c85bdce7e62a02e74086324819abfb120576f29db57d`.
- [ ] Crear una pantalla solo en debug y reutilizar lo que encaje de F0.3. Probar conexión, reproducción de una canción, pausa, reanudación, seek, estado y posición, cambio de canción y evento de fin.
- [ ] Medir la precisión del seek y de la posición reportada. Comprobar el comportamiento en segundo plano, con la app oficial ausente, sin sesión, sin Premium si hay una cuenta disponible y al perder y recuperar la conexión.
- [ ] Buscar canciones en la Web API con acceso Personal y comprobar si aparece `external_ids.isrc`. Registrar los límites de acceso y el comportamiento ante errores de cuota. [Get Track](https://developer.spotify.com/personal/documentation/web-api/reference/get-track)
  En la pantalla de depuración, la URL de cada canción se puede seleccionar. La interfaz final deberá abrir la ficha de Spotify al tocar el enlace.
- [ ] Identificar el flujo de autenticación que usa el paquete, probar la obtención del token de la primera autorización al conectar y su caducidad de una hora, que ya no afecta a la búsqueda, y comprobar si permite renovar mediante Authorization Code con PKCE sin Client Secret. [PKCE](https://developer.spotify.com/documentation/web-api/tutorials/code-pkce-flow) · [Renovación de tokens](https://developer.spotify.com/documentation/web-api/tutorials/refreshing-tokens)
  En Android, `getAccessToken` solicita `TOKEN` al SDK oficial de autenticación. Este puede usar PKCE, pero `spotify_sdk` 4.5.0 solo devuelve el token de acceso. El PoC lo solicita solo para la primera autorización al conectar. La búsqueda no lo usa. [Changelog de Spotify Android Auth](https://github.com/spotify/android-auth/blob/master/CHANGELOG.md)
  Si la ventana de Spotify nunca devuelve un resultado de autorización, la pantalla queda esperando y el plugin conserva la operación pendiente.

**Criterio de salida en emulador**
- [ ] Con una cuenta Premium documentar qué operaciones funcionan, las medidas de seek y posición, el resultado de la búsqueda, la obtención del token de la primera autorización al conectar y cualquier bloqueo reproducible.

**Validación posterior**
- Motorola Edge 60 Fusion, Android 17 (API 37), Spotify `9.2.10.3040`, 2026-12-29. El primer intento de App Remote quedó en «Conectando». `logcat` mostró `Background activity launch blocked` al intentar abrir `AuthorizationActivityInternalProxy` desde segundo plano, y el SDK nunca llamó a `onFailure`. `getAccessToken` sí abrió la autorización desde nuestra actividad visible.
- Tras autorizar en primer plano, conectar tardó 433–592 ms, reproducir 275 ms, pausar 321–371 ms y reanudar 285 ms. El primer estado de Spotify que confirmó cada orden dio esas latencias y, en los saltos de ±10 s, una latencia de 162–268 ms con una diferencia de 0 ms. Estas medidas corresponden al estado reportado por Spotify. El audio quedó fuera de la medición.
- En ventanas de 20 consultas de posición cada 3 s, la mediana fue de 0,5–3 ms. El máximo absoluto fue de 34–40 ms en primer plano y de 105 ms en la primera consulta al volver de segundo plano. Cada diferencia se calcula contra la posición estimada a partir de la consulta anterior. La estimación se reinicia con cada consulta.
- La búsqueda devolvió carátula, duración e ISRC. El fin se infirió correctamente y Spotify inició otra canción sin una orden de la prueba. Se atribuyó el cambio al autoplay como hipótesis. La sala tendrá que ordenar a tiempo la reproducción de la siguiente canción de su cola.
- En segundo plano la música siguió sonando y las consultas se detuvieron unos 11 s, hasta volver a abrir la app. Android pudo haber congelado el proceso, pendiente de confirmar. Estudiar un servicio en primer plano.
- Con el APK final en el mismo Motorola (2026-12-29), tras aceptar una vez, dos cierres forzados de Music Jam seguidos de reaperturas conectaron automáticamente en 409 ms y 360–395 ms. Desconectar y pulsar Conectar tardó 395 ms. El registro de Android mostró cero ventanas de permiso en los tres casos. Spotify seguía abierto en segundo plano. Falta probar con Spotify cerrado y tras reiniciar el móvil.
- En esa versión, la búsqueda sin un token vigente mostraba «Agree». Se decidió buscar desde el servidor.
  Límite aceptado del PoC: si se sale antes del timeout de 15 s de App Remote, la marca se conserva.
- F0.7 sigue abierta. Pendientes la pantalla bloqueada, Spotify cerrado, el reinicio del móvil, la pérdida de conexión y la prueba con dos cuentas.
- [ ] Con dos cuentas Premium, comprobar si ambos clientes pueden reproducir la misma canción, hacer seek y mantenerse dentro del umbral de sincronización del plan.
- [ ] Repetir los escenarios que requieren un móvil físico cuando lo indique el usuario.

**Búsqueda desde el servidor**

La búsqueda usa la Edge Function [`spotify-search`](01-modelo-datos-supabase.md#edge-function-spotify-search) con Client Credentials, sin token de usuario. La app reserva `getAccessToken` para la primera autorización al conectar. Buscar funciona sin conexión con la app de Spotify. [Client Credentials](https://developer.spotify.com/documentation/web-api/tutorials/client-credentials-flow)

- [x] Implementar la función, con pruebas en Node que simulan las respuestas de Spotify.
- [x] Conectar la búsqueda de la pantalla de depuración a la función y retirar la búsqueda con token de usuario.
- [x] Desplegar la función en el proyecto cloud y probarla con la clave publishable (2026-12-29).
  - Tres búsquedas respondieron `200` con 10 resultados cada una: la primera en 949 ms, la misma repetida en 383 ms y otra con acentos en 447 ms. Son mediciones únicas.
  - Una consulta corta y un cuerpo de 5 KB dieron `400 BAD_QUERY`, un `GET` dio `405` y una petición sin clave dio `401 UNAUTHORIZED`.
  - Una clave falsa dio `401` «Invalid API key» con cuerpo `{message, hint}`. Parece responder el gateway de Supabase, no la función.
- [x] Buscar desde la app en el teléfono y comprobar que no abre ninguna ventana de permiso, con Spotify conectado y sin conectar (Motorola Edge 60 Fusion, Android 17, 2026-12-29).
  - «electric feel mgmt» con App Remote conectado y «cafe tacvba eres» sin conectar mostraron resultados con ISRC.
  - El registro de actividades de Android no recogió ninguna ventana de autorización de Spotify durante la prueba.
  - La conexión al abrir la pantalla tardó 4955 ms, más que los 433–592 ms anteriores. Es una sola medición y no se ha determinado la causa.
- [x] Comprobar con Client Credentials si llegan el ISRC y la carátula. Los 30 resultados incluyeron ISRC, carátula y duración. La referencia de Spotify marca `external_ids` como obsoleto. [Search](https://developer.spotify.com/documentation/web-api/reference/search)

**Adaptaciones tras F0.7**
- Revisar la validación de `add_queue_item`, la búsqueda y su caché, el adaptador de `PlayerPort`, el tratamiento de los errores de YouTube 101/150 y la aplicación de [R1](90-riesgos-y-decisiones-abiertas.md#riesgos) según el proveedor.
