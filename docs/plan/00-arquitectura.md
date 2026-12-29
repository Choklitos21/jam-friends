# 00 · Arquitectura y decisiones

[← Índice](README.md)

## Vista general

```
┌──────────────────────────┐        HTTPS (REST/RPC)         ┌─────────────────────────────┐
│  App Flutter (Android/iOS)│ ─────────────────────────────▶ │ Supabase                    │
│  - Riverpod               │        WSS (Realtime)          │  - Auth (Google id_token)   │
│  - go_router              │ ◀────────────────────────────▶ │  - Postgres + RLS + RPC     │
│  - supabase_flutter       │                                │  - Realtime (changes/presence)│
│  - youtube_player         │        Functions (HTTPS)        │  - pg_cron (limpieza/host)  │
│    (WebView)              │ ─────────────────────────────▶ │  - Edge Fn youtube-search ──┼──▶ YouTube Data API v3
│                           │                                │  - Edge Fn spotify-search ──┼──▶ Spotify Web API
└──────────┬───────────────┘                                 └─────────────────────────────┘
           │ PlayerPort → adaptador de YouTube
           ▼
   YouTube IFrame Player (embebido, visible)

Hosting estático gratis (Cloudflare Pages *.pages.dev):
  /.well-known/assetlinks.json · /.well-known/apple-app-site-association · /j/<code> (página de respaldo)
```

## ADR-01 · Supabase en lugar de FastAPI + PostgreSQL

**Contexto.** El spec (§8) propone FastAPI + PostgreSQL + WebSocket. El usuario prefiere Supabase si alcanza para todo.

**Decisión.** Usar Supabase como único backend. Así cubre cada pieza del spec:

| Necesidad del spec | Solución en Supabase |
|---|---|
| Login con Google y validación en el backend | `google_sign_in` nativo obtiene el `idToken`, y después `supabase.auth.signInWithIdToken(provider: OAuthProvider.google, idToken, accessToken)`. Supabase valida la firma y la audiencia contra el Web/Server client ID |
| PostgreSQL | Postgres de Supabase, con migraciones versionadas en `supabase/migrations/` |
| WebSocket en tiempo real | Supabase Realtime: *Postgres Changes* para cola, estado y miembros; *Presence* para quién está online |
| Lógica autoritativa (permisos, cola, estado) | Funciones Postgres `SECURITY DEFINER` expuestas por RPC. Son atómicas (una transacción), validan membresía e incrementan versiones. **Los clientes nunca escriben tablas directamente** |
| Búsqueda en Spotify con el Client Secret protegido | Edge Function [`spotify-search`](01-modelo-datos-supabase.md#edge-function-spotify-search) con Client Credentials. Sus credenciales viven en los secrets de Supabase. Los resultados no se guardan |
| Búsqueda en YouTube con la API key protegida | Edge Function `youtube-search` (Deno). La key vive en los secrets de Supabase. La cache va en la tabla `search_cache` |
| Timers del servidor (desconexiones, transferencia de host) | Heartbeat por RPC + job de `pg_cron` cada minuto |
| Dominio HTTPS para links | Hosting estático gratis aparte (Supabase no sirve bien `/.well-known/`) |

**Cuándo reconsiderarlo (backend dedicado):** si se necesita lógica con timers del lado del servidor más fina que 1 minuto y que no pueda resolverse desde los clientes; si la latencia de Realtime hace imposible la sincronización percibida; o si se superan los límites del plan gratuito. Se evalúa al terminar la Etapa 3.

## ADR-02 · Riverpod para el estado

`flutter_riverpod` + `riverpod_annotation` + `riverpod_generator`. Encaja bien con streams de Realtime, se prueba sin `BuildContext` y permite sobreescribir providers en los tests.

## ADR-03 · go_router para navegación y deep links

Rutas declarativas, `redirect` para el guard de autenticación y la ruta `/j/:code` para App Links y custom scheme.

## ADR-04 · `supabase_flutter` como cliente único

Reemplaza a `http`/`dio` y a `web_socket_channel` (listados en el §12.3 del spec): trae REST, RPC, Realtime, Functions y persistencia de sesión. Es una desviación documentada del spec.

## ADR-05 · Android primero

No hay Mac disponible. Todo se desarrolla y valida en Android. Las tareas de iOS están agrupadas en [15-ios-diferido.md](15-ios-diferido.md). El código de Flutter se mantiene multiplataforma desde el principio: nada de APIs exclusivas de Android sin una alternativa.

## ADR-06 · Modelos inmutables

`freezed` + `json_serializable` para las entidades (`Jam`, `JamMember`, `QueueItem`, `PlaybackState`, `SearchResult`, `HistoryEntry`).

## ADR-07 · Costo cero (salvo YouTube Music Premium)

Verificado el 2026-09-28. Revisar si cambian los planes de los proveedores.

| Recurso | ¿Gratis? | Límite / condición | Decisión |
|---|---|---|---|
| Supabase (Auth, Postgres, Realtime, Edge Functions, pg_cron) | ✅ Free plan | 2 proyectos activos, 500 MB de DB, 50k MAU, 200 conexiones Realtime simultáneas, 2M mensajes/mes, 500k invocaciones de Edge Functions, 5 GB de egress. **Se pausa tras 1 semana sin actividad** | Alcanza de sobra para el MVP. Si se pausa, se reactiva desde el dashboard |
| Google Cloud (proyecto, OAuth, client IDs) | ✅ | No requiere cuenta de facturación. Los scopes básicos (`openid`, `email`, `profile`) no requieren verificación | Consent screen en modo *Testing* (hasta 100 usuarios de prueba) durante el MVP |
| YouTube Data API v3 | ✅ | 10.000 unidades/día. `search.list` = 100 unidades (~100 búsquedas/día); `videos.list` = 1. No se puede comprar cuota, solo pedirla con auditoría | Cache compartida, debounce y límite por usuario |
| YouTube IFrame Player | ✅ | Políticas de YouTube | — |
| Hosting de links | ✅ | Cloudflare Pages `*.pages.dev` (o Netlify `*.netlify.app`) | **No se compra dominio** |
| Flutter, paquetes pub, Supabase CLI, Docker, Android Studio | ✅ | — | — |
| Distribución Android | ✅ | APK firmado por sideload o **Firebase App Distribution** | Es la distribución por defecto |
| Google Play Console | ❌ USD 25, pago único | Solo para Play Store | 💲 Opcional (F4.9) |
| iOS en un iPhone propio | ✅ Apple ID gratis ("Personal Team") | Requiere Mac + Xcode. El perfil expira cada 7 días. **Sin Associated Domains (no hay Universal Links)** | Fallback: custom scheme `ytjam://j/<code>` |
| Apple Developer Program | ❌ USD 99/año | TestFlight, App Store, Universal Links | 💲 Opcional (FI.7) |
| Mac | ❌ hardware | Obligatorio para compilar iOS localmente | **Codemagic Free**: 500 min/mes de macOS M2 para compilar y probar en simulador |

**Conclusión:** el MVP completo en Android se construye, prueba y distribuye con costo cero. En iOS es gratis en simulador (Codemagic) o en un iPhone propio si aparece un Mac. Publicar en las tiendas es opcional y tiene costo.

## ADR-08 · Una canción con una referencia por proveedor

**Decisión.** Compartir los metadatos de la canción y guardar sus referencias por proveedor en `provider_refs` (`jsonb`) en la misma fila de cola para entregarlos juntos por Realtime. La búsqueda devuelve el mismo formato y `PlayerPort` aísla la reproducción de cada proveedor. [Modelo de datos](01-modelo-datos-supabase.md#queue_items)

**Orden aprobado por el usuario el 2026-12-29.** Spotify primero, empezando por [F0.7](10-etapa-0-setup-y-poc.md#f07--poc-de-spotify-en-android), y YouTube después. Las salas mixtas quedan en espera hasta recibir confirmación escrita de Spotify.

**Alternativas descartadas.** Un ID fijo de YouTube acoplaría la cola a ese proveedor. Una tabla hija obligaría a combinar eventos de Realtime para reconstruir el ítem.

## Estructura de carpetas

```
lib/
  main.dart                     # bootstrap: Supabase.initialize, ProviderScope
  app.dart                      # MaterialApp.router
  core/
    config/env.dart             # lectura de --dart-define
    router/app_router.dart      # go_router + guard de auth + /j/:code
    supabase/supabase_providers.dart
    theme/app_theme.dart
    utils/clock_sync.dart
    widgets/                    # componentes compartidos
  features/
    auth/{data,domain,presentation}
    jam/{data,domain,presentation}      # crear, pantalla JAM, participantes
    invite/presentation                 # código, QR, compartir
    join/presentation                   # código/QR/link + modo de escucha
    search/{data,domain,presentation}
    queue/{data,domain,presentation}
    player/{data,domain,presentation}   # wrapper del player + PlaybackSyncController
    history/{data,domain,presentation}
test/                            # espejo de lib/
supabase/
  config.toml
  migrations/                    # YYYYMMDDHHMMSS_<nombre>.sql
  functions/spotify-search/      # index.ts, handler.ts y sus pruebas
  functions/youtube-search/index.ts
  seed.sql
  tests/                         # pgTAP
web-links/                       # sitio estático para Cloudflare Pages
  .well-known/assetlinks.json
  .well-known/apple-app-site-association
  j/index.html                   # respaldo: "Abrir en la app" / instrucciones
  _headers                       # content-type correcto para .well-known
env/
  example.json                   # plantilla sin valores reales (versionada)
  dev.json                       # local, en .gitignore
```

Convención de capas por feature: `data/` (repositorios que hablan con Supabase), `domain/` (modelos freezed y lógica pura) y `presentation/` (pantallas, widgets y providers/notifiers).

## Dependencias

Se agregan con `flutter pub add` en F0.2 y siguientes, fijando la versión que quede en `pubspec.lock`:

| Paquete | Uso | Feature |
|---|---|---|
| `flutter_riverpod`, `riverpod_annotation` | Estado | F0.2 |
| `go_router` | Navegación y deep links | F0.2 |
| `youtube_player` | Player embebido | F0.3 |
| `supabase_flutter` | Backend completo | F0.5 |
| `google_sign_in` | Login nativo | F1.1 |
| `qr_flutter` | Generar QR | F1.5 |
| `share_plus` | Share sheet (WhatsApp) | F1.5 |
| `mobile_scanner` | Escanear QR | F1.6 |
| `freezed_annotation`, `json_annotation` | Modelos | F1.3 |
| dev: `build_runner`, `riverpod_generator`, `freezed`, `json_serializable`, `mocktail` | Codegen y tests | F0.2 / F1.3 |

`riverpod_lint` queda pospuesto: hoy es incompatible con Riverpod 3.4 por la versión de `analyzer`.

`flutter_secure_storage` solo se agrega si aparece algo que guardar además de la sesión, que ya persiste `supabase_flutter`.

## Entornos y secretos

- La app lee su configuración con `flutter run --dart-define-from-file=env/dev.json`:
  - `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` (publishable: la protege RLS, no es un secreto de backend)
  - `GOOGLE_WEB_CLIENT_ID` (serverClientId para `google_sign_in`)
  - `INVITE_BASE_URL` (ej. `https://yt-jam.pages.dev`)
- `env/*.json`, salvo `env/example.json`, va en `.gitignore`.
- **Solo en el backend** (`supabase secrets set`): `YOUTUBE_API_KEY`, `SPOTIFY_CLIENT_ID` y `SPOTIFY_CLIENT_SECRET`. El Client ID de Spotify también va en la app, para App Remote. Los demás, nunca en la app, en el repo, en capturas ni en prompts.
- El keystore de release de Android y `key.properties` quedan fuera del repo (`.gitignore`), con copia de respaldo privada.
- Regla del workspace: no pegar tokens, keys ni credenciales en chats, issues ni documentos. Si hace falta mostrar una configuración, usar valores ficticios.

## Calidad

- `flutter analyze` sin warnings; lints de `flutter_lints` (`riverpod_lint` cuando sea compatible).
- Tests unitarios de la lógica pura (sync, clock, orden de cola) con cobertura razonable. Widget tests de las pantallas clave. pgTAP para RPC, RLS y cron.
- Codegen: `dart run build_runner build --delete-conflicting-outputs`.
