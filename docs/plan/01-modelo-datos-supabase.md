# 01 · Modelo de datos y backend en Supabase

[← Índice](README.md)

Esta es la referencia del esquema. Las migraciones concretas se escriben en las features F1.3, F2.1, F3.1 y F4.x; este documento es el contrato que siguen.

## Principios

- **Una sola fuente de verdad:** Postgres. Los clientes leen por `select` (con RLS) y Realtime, y **mutan solo por RPC**.
- Cada RPC corre en una transacción, valida que `auth.uid()` sea miembro activo de la JAM y **bloquea la fila de la JAM** (`select … for update`) para serializar las operaciones concurrentes sobre la misma JAM.
- Toda mutación de la cola incrementa `playback_state.queue_version`, y toda mutación de reproducción incrementa `playback_state.state_version`.
- Las marcas de tiempo son `timestamptz` generadas con `now()` del servidor, nunca con el reloj del cliente.

## Tablas

### `profiles`
| Columna | Tipo | Notas |
|---|---|---|
| id | uuid PK → `auth.users.id` | |
| name | text | `raw_user_meta_data->>'full_name'` |
| photo_url | text null | `raw_user_meta_data->>'avatar_url'` |
| created_at | timestamptz default now() | |

Se llena con un trigger `on auth.users insert` y se actualiza en cada login si cambió el nombre o la foto. El `googleId` del spec queda en `auth.identities`, no se duplica.

### `jams`
| Columna | Tipo | Notas |
|---|---|---|
| id | uuid PK default gen_random_uuid() | |
| name | text not null | 1–60 caracteres |
| code | text not null | 6 caracteres de `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` |
| host_user_id | uuid → profiles | host vigente (único) |
| primary_device_member_id | uuid null → jam_members.id | dispositivo principal |
| status | text check in ('active','closed') | |
| created_at, closed_at | timestamptz | |

Índice único parcial: `unique (code) where status = 'active'`. Así el código se puede reutilizar cuando la JAM se cierra.

### `jam_members`
| Columna | Tipo | Notas |
|---|---|---|
| id | uuid PK | |
| jam_id | uuid → jams | |
| user_id | uuid → profiles | |
| listen_mode | text check in ('remote','primary') | `primary` = escucha desde el dispositivo principal |
| joined_at | timestamptz | |
| last_seen_at | timestamptz | lo actualiza `heartbeat` |
| left_at | timestamptz null | null = miembro activo |

Índice único parcial: `unique (jam_id, user_id) where left_at is null`. Un usuario tiene una sola membresía activa por JAM; si vuelve a entrar, se crea una fila nueva o se reactiva la anterior.

### `queue_items`
| Columna | Tipo | Notas |
|---|---|---|
| id | uuid PK | identidad del ítem (permite duplicados de la misma canción, RF-10) |
| jam_id | uuid → jams | |
| provider_refs | jsonb not null | referencias de la canción por proveedor |
| title, artist | text | metadatos comunes mostrados |
| image_url | text null | imagen común mostrada |
| duration_ms | int null | duración común mostrada |
| added_by | uuid → profiles | RF-09 |
| position | numeric not null | orden fraccional: agregar = `max+1`; mover = punto medio entre vecinos |
| status | text check in ('queued','removed') | los ítems quitados no se borran (auditoría básica) |
| created_at | timestamptz | |

`provider_refs` tiene la forma `{"youtube":{"id":"…","durationMs":123000}}`. En el contrato documentado para YouTube, `add_queue_item` exige un objeto con `youtube` como única clave y una referencia con `id` de texto no vacío. La RPC normaliza `0` a `null` tanto en `durationMs` como en `p_duration_ms` y exige un entero positivo o `null` en ambos. [ADR-08](00-arquitectura.md#adr-08--una-canción-con-una-referencia-por-proveedor)

**Semántica de la cola.** La cola es la lista de ítems `queued` ordenada por `position`. El ítem actual es el que apunta `playback_state.current_queue_item_id`. Los ítems con `position` menor que el actual ya sonaron y se muestran atenuados; los de `position` mayor son los próximos. Ir a *siguiente* toma el primer ítem con position mayor que la del actual, e ir a *anterior* el último con position menor. Si se quita el ítem actual, se avanza al siguiente.

Si las posiciones fraccionales se acercan demasiado (diferencia menor a 1e-9), la RPC `move_queue_item` renumera la cola de esa JAM (1, 2, 3…).

### `playback_state`
| Columna | Tipo | Notas |
|---|---|---|
| jam_id | uuid PK → jams | una fila por JAM, se crea en `create_jam` |
| current_queue_item_id | uuid null → queue_items | null = nada seleccionado |
| is_playing | bool default false | |
| position_ms | int default 0 | posición en el instante `reference_time` |
| reference_time | timestamptz | instante del servidor al que corresponde `position_ms` |
| queue_version | int default 0 | |
| state_version | int default 0 | |
| updated_at | timestamptz | |

### `playback_history`
| Columna | Tipo | Notas |
|---|---|---|
| id | uuid PK | |
| jam_id | uuid → jams | |
| queue_item_id | uuid → queue_items | |
| provider_refs | jsonb not null | copia de las referencias del ítem |
| title, artist, image_url | copia de los metadatos | |
| duration_ms | int null | copia de la duración común del ítem |
| started_at | timestamptz | al iniciar la reproducción de esa selección |
| ended_at | timestamptz null | al cambiar de ítem |

### `search_cache`
| Columna | Tipo | Notas |
|---|---|---|
| provider | text, parte de la PK | `youtube` en `youtube-search` |
| query_norm | text, parte de la PK | minúsculas, trim, espacios colapsados |
| results | jsonb | lista de `{providerRefs,title,artist,imageUrl,durationMs}` |
| fetched_at | timestamptz | TTL de 24 h: los catálogos cambian poco y la cuota es escasa |

Clave primaria `(provider, query_norm)`. Cada resultado entrega los metadatos comunes y `providerRefs` con la misma estructura JSON que recibe `p_provider_refs` en `add_queue_item`.

### `search_usage` (rate-limit)
| Columna | Tipo | Notas |
|---|---|---|
| user_id | uuid | |
| day | date | |
| count | int | tope diario por usuario (ej. 30 búsquedas que llegan a YouTube; las que salen de la cache no cuentan) |

## RLS

- Todas las tablas tienen RLS habilitado.
- `profiles`: `select` para usuarios autenticados sobre perfiles que comparten una JAM activa con ellos, y sobre el propio.
- `jams`, `jam_members`, `queue_items`, `playback_state`, `playback_history`: `select` para `authenticated` solo si `private.is_active_member(jam_id)` confirma una membresía activa de `auth.uid()`.
- **Ninguna** política de `insert`, `update` ni `delete` para `authenticated`. Todo pasa por RPC.
- `search_cache` y `search_usage`: sin acceso desde el cliente; solo la Edge Function con el service role.

## Funciones RPC

Las RPC de la JAM son `security definer` con `set search_path = public`. PostgreSQL concede `EXECUTE` a `PUBLIC` por defecto. En la misma transacción de creación, aplicar `revoke execute … from public, anon` antes de `grant execute … to authenticated` para cada firma. Ubicar las funciones internas de las RPC y del cron, como `_remove_member`, en un esquema fuera de la API, llamarlas con el esquema explícito y revocar `EXECUTE` de `public, anon, authenticated`. [Privilegios en PostgreSQL](https://www.postgresql.org/docs/current/ddl-priv.html)

`private.is_active_member(jam_id)` vive en el esquema `private`, fuera de la API. Es `security definer`, `stable`, con `set search_path = ''` y nombres calificados en el cuerpo. Revocar `EXECUTE` a `PUBLIC` y `anon` y conceder a `authenticated` `EXECUTE` sobre esta función y `USAGE` sobre el esquema. RLS evalúa la llamada con el rol de quien consulta. La concesión se limita a la auxiliar de RLS. `_remove_member` mantiene sus revocaciones. [Evaluación de políticas en PostgreSQL](https://www.postgresql.org/docs/current/sql-createpolicy.html#SQL-CREATEPOLICY-NOTES)

Las RPC devuelven el estado relevante para evitar un fetch adicional. Los errores usan códigos legibles (`JAM_NOT_FOUND`, `NOT_MEMBER`, `STALE_STATE`, `INVALID_CODE`…). `server_now()` se ejecuta con los permisos del invocador y conserva su permiso explícito para `anon` y `authenticated` porque se usa para comprobar la conexión antes del login.

| RPC | Efecto | Feature |
|---|---|---|
| `create_jam(p_name text) → jams` | Genera un código único; crea `jams`, la membresía del creador (`listen_mode='remote'` por defecto; el creador puede cambiarlo), `playback_state` vacío, host = creador y principal = la membresía del creador | F1.3 |
| `get_jam_by_code(p_code text) → {id,name,host_name,member_count}` | Vista previa antes de unirse; no requiere membresía | F1.3 |
| `join_jam(p_code text, p_listen_mode text) → jams` | Crea o reactiva la membresía. Error si la JAM está cerrada o no existe | F1.3 |
| `leave_jam(p_jam_id uuid)` | Marca `left_at`. Si era host, lo transfiere al miembro activo más antiguo. Si era principal, pone `primary_device_member_id = null`. Si no quedan miembros, `status='closed'` y `is_playing=false` | F1.3 / F4.1 / F4.2 |
| `heartbeat(p_jam_id uuid)` | `last_seen_at = now()` | F1.9 |
| `set_listen_mode(p_jam_id, p_mode)` | Cambia el modo del miembro | F3.6 |
| `add_queue_item(p_jam_id, p_provider_refs jsonb, p_title, p_artist, p_image_url, p_duration_ms) → queue_items` | Valida las referencias según [`queue_items`](#queue_items) e inserta al final. Si no hay ítem actual, lo selecciona sin reproducir (`is_playing=false`) | F2.1 |
| `remove_queue_item(p_item_id)` | `status='removed'`; si era el actual, avanza al siguiente | F2.1 |
| `move_queue_item(p_item_id, p_after_item_id uuid null)` | Lo reubica justo después de `p_after_item_id` (null = al principio) | F2.1 |
| `playback_play(p_jam_id, p_expected_version)` | `is_playing=true`, `reference_time=now()` (conserva `position_ms`) | F3.1 |
| `playback_pause(p_jam_id, p_expected_version)` | Congela `position_ms` = posición calculada; `is_playing=false` | F3.1 |
| `playback_seek(p_jam_id, p_position_ms, p_expected_version)` | `position_ms=p`, `reference_time=now()` | F3.1 |
| `playback_next(p_jam_id)` / `playback_previous(p_jam_id)` | Cambian el ítem actual y ponen `position_ms=0`. En `previous`, si la posición es mayor a 3 s, reinicia la canción actual | F3.1 |
| `play_item(p_jam_id, p_item_id)` | Salta a un ítem de la cola al tocarlo | F3.4 |
| `advance_if_current(p_jam_id, p_expected_item_id)` | Solo avanza si el actual sigue siendo `p_expected_item_id` (idempotente ante múltiples reportes de *ended*). Si no hay siguiente, `is_playing=false` y el actual queda en null | F3.8 |
| `set_primary_device(p_jam_id, p_member_id)` | Cambia el dispositivo principal (cualquier miembro puede ofrecerse o el host asignarlo) | F3.6 |
| `transfer_host(p_jam_id, p_user_id)` | Solo el host actual | F4.1 |
| `server_now() → timestamptz` | Reloj del servidor para el chequeo de conexión y el cálculo del offset | F0.5, F3.2 |

**Control optimista.** Las RPC de play/pause/seek reciben `p_expected_version`. Si no coincide con `state_version`, **se aplican igual** cuando la intención es inequívoca (play y pause son idempotentes); en seek lanzan `STALE_STATE` y el cliente refresca. Así se evitan pausas "fantasma" por carreras sin frustrar a los usuarios.

**Historial dentro de las RPC.** Al cambiar o vaciar `current_queue_item_id`, cerrar la entrada abierta en la misma transacción. Abrir una entrada la primera vez que esa selección queda con `is_playing=true`, sea al seleccionar el ítem en reproducción o al llamar `playback_play` después de seleccionarlo en pausa. La entrada copia `provider_refs` y los metadatos comunes, incluido `duration_ms`, y permanece abierta al pausar y reanudar. [F4.3](14-etapa-4-cierre-mvp.md#f43--historial)

## Cron (`pg_cron`, incluido en el plan gratuito)

Job `jam_housekeeping`, cada 1 minuto:
1. Membresías activas con `last_seen_at < now() - interval '90 seconds'`: se aplica la misma lógica que `leave_jam` (transferir host, liberar principal, cerrar la JAM si queda vacía).
2. JAMs `active` sin miembros activos: `status='closed'`.
3. Limpieza de `search_cache` con más de 7 días y de `search_usage` con más de 30 días.

La lógica compartida con `leave_jam` vive en una función interna `_remove_member(member_id)`, así no se duplica.

## Realtime

- Publicación `supabase_realtime`: se agregan `jams`, `jam_members`, `queue_items` y `playback_state`.
- El cliente abre **un canal por JAM** (`jam:<jam_id>`) con:
  - `postgres_changes` en cada tabla, con filtro `jam_id=eq.<id>` (en `jams`: `id=eq.<id>`).
  - `presence` con `{user_id, member_id, listen_mode}` para mostrar el indicador "online" al instante. `last_seen_at` sigue siendo la fuente para el cron.
- RLS también aplica a Postgres Changes: el usuario solo recibe cambios de las JAMs de las que es miembro.
- Alternativa, si el volumen o el filtrado dan problemas: triggers con `realtime.broadcast_changes()` hacia un topic privado por JAM. Se decide en F2.6 o F3.5 si hace falta.

### Mapeo de eventos del spec (§7) a mecanismo

| Evento del spec | Mecanismo |
|---|---|
| participant_joined / participant_left | `jam_members` INSERT/UPDATE (`left_at`) + Presence |
| queue_item_added / removed / reordered | `queue_items` INSERT/UPDATE (`status`, `position`) |
| playback_play / pause / seek / next / previous | `playback_state` UPDATE |
| primary_device_changed / host_transferred | `jams` UPDATE (`primary_device_member_id`, `host_user_id`) |

## Edge Function `youtube-search`

- `POST /functions/v1/youtube-search` con body `{ "q": "..." }`. Busca exclusivamente en YouTube. Requiere el JWT del usuario (verificación por defecto de Supabase).
- Flujo:
  1. Normaliza `q` y exige al menos 2 caracteres.
  2. Si hay un hit para `('youtube', query_norm)` en `search_cache` dentro del TTL, lo devuelve.
  3. Revisa `search_usage` del usuario. Si superó el tope, responde `429 {code:"USER_LIMIT"}`.
  4. Llama `search.list` con `part=snippet&type=video&videoEmbeddable=true&videoCategoryId=10&maxResults=10&q=…&key=$YOUTUBE_API_KEY` (100 unidades).
  5. Llama **una sola vez** `videos.list` con `part=contentDetails,snippet&id=<ids separados por coma>` (1 unidad) para traer las duraciones ISO 8601. Las convierte a ms y usa `null` si la duración falta o es 0.
  6. Mapea el ID de YouTube a `providerRefs.youtube.id` y la duración a `providerRefs.youtube.durationMs` y al metadato común. Guarda y devuelve el [resultado neutral](#search_cache).
- Errores: si YouTube responde `403 quotaExceeded`, la función devuelve `503 {code:"QUOTA_EXCEEDED"}` y la app muestra "Búsqueda no disponible por hoy".
- `title` y `artist`: se decodifican las entidades HTML. `artist` = `snippet.channelTitle`, sin el sufijo " - Topic".
- `videoEmbeddable=true` reduce los errores 101/150 del player.

## Edge Function `spotify-search`

Implementada en [F0.7](10-etapa-0-setup-y-poc.md#f07--poc-de-spotify-en-android) y desplegada en el proyecto cloud el 2026-12-29. Ese mismo día se probó desde la app en un teléfono Android.

- `POST /functions/v1/spotify-search` con body `{ "q": "..." }`. La función recorta `q`, colapsa los espacios y exige entre 2 y 100 caracteres. El cuerpo admite hasta 4 KB.
- **Acceso con sesión (F1.1, publicación y prueba real pendientes).** Antes de leer el cuerpo, la función exige un JWT de usuario en `Authorization: Bearer` y consulta `GET /auth/v1/user` en el propio proyecto con un límite de 5 s. Auth verifica la firma con claves asimétricas o con el secreto heredado. La función exige el emisor del proyecto, audiencia y rol `authenticated`, vigencia y sesión de un usuario que no sea anónimo. Se mantiene `verify_jwt = false` para aplicar este contrato en la función con ambos tipos de firma. Para llamar a Auth usa la clave pública incorporada al runtime, con la clave anon heredada como alternativa. [Verificación de JWT](https://supabase.com/docs/guides/auth/jwts) · [Variables de las funciones](https://supabase.com/docs/guides/functions/secrets)
  El emisor esperado es `SUPABASE_URL` seguido de `/auth/v1`. Con `supabase functions serve`, la variable apunta al gateway interno y el emisor de las sesiones locales es distinto. La función rechaza esas sesiones. Las pruebas Node simulan Auth y la comprobación con sesiones reales queda para el proyecto alojado. [Entorno de desarrollo de Edge Functions](https://supabase.com/docs/guides/functions/development-environment)
- `SPOTIFY_CLIENT_ID` y `SPOTIFY_CLIENT_SECRET` viven en los secrets de Supabase. El token de Client Credentials se guarda solo en la memoria de cada instancia, hasta un minuto antes de caducar, y las peticiones simultáneas comparten su solicitud. Ante un `401` de la búsqueda se renueva una sola vez.
- Llama a `GET /v1/search` con `type=track`, `limit=10` y `market=CO`. Cada llamada a Spotify vence a los 5 s.
- **Sin caché:** los resultados no se guardan en `search_cache` ni en otra tabla, porque las condiciones de Spotify restringen almacenar su contenido. [Condiciones para desarrolladores](https://developer.spotify.com/terms)
- Responde `200` con una lista de `{providerRefs,title,artist,imageUrl,durationMs}`. La referencia es `{"spotify":{"id":"…","uri":"spotify:track:…","durationMs":123000,"isrc":"…"}}`. `isrc` se omite si Spotify no lo entrega. `imageUrl` y las duraciones usan `null` cuando faltan. `add_queue_item` aún no acepta esta referencia.

| Caso | Respuesta |
|---|---|
| Consulta inválida o cuerpo de más de 4 KB | `400 BAD_QUERY` |
| Sesión ausente, inválida, caducada o anónima | `401 UNAUTHORIZED` |
| Auth indisponible, sin configuración, sin respuesta a tiempo o con HTTP `401` o `404` | `503 AUTH_UNAVAILABLE` |
| Clave de API que el gateway de Supabase no reconoce | `401` con cuerpo `{message, hint}`, emitido por el gateway antes de llegar a la función |
| Otro método | `405 METHOD_NOT_ALLOWED` |
| `429` de Spotify con `reason: QUOTA_EXCEEDED` | `503 QUOTA_EXCEEDED` |
| Otro `429` de Spotify | `429 RATE_LIMITED` |
| Faltan los secrets de Spotify o hay un fallo interno | `500 INTERNAL_ERROR` |
| Otro fallo de Spotify, vencimiento, respuesta inválida o con todos sus elementos descartados | `502 UPSTREAM_ERROR` |

Los errores tienen la forma `{code}`. Si Spotify informa `Retry-After` en segundos, los dos casos de `429` lo incluyen en la cabecera y como `retryAfter` en el cuerpo, porque `functions_client` no expone las cabeceras a la app. La función no reintenta un `429`. Las respuestas y los registros excluyen secretos, tokens, correo e ID del usuario, la consulta y el cuerpo de error de Spotify. [Límites de Spotify](https://developer.spotify.com/documentation/web-api/concepts/rate-limits)

Pruebas: `node --test supabase/functions/spotify-search/handler.test.ts`, con un Node que ejecute TypeScript.

## Tests de base de datos

`supabase test db` con pgTAP en `supabase/tests/`:
- Las RLS impiden leer JAMs ajenas y cualquier escritura directa.
- pgTAP comprueba con `has_function_privilege` que `anon` carece de `EXECUTE` en las RPC de la JAM, que `authenticated` puede ejecutar las RPC expuestas, que ambos carecen de permiso para `_remove_member` y que `server_now()` sigue disponible para ambos.
- pgTAP comprueba `EXECUTE` de `private.is_active_member` y `USAGE` del esquema para `authenticated`, y su ausencia para `anon`. Ejecuta lecturas bajo RLS como miembro activo y como usuario autenticado ajeno a la JAM.
- `create_jam` genera un código válido y único; `join_jam` rechaza JAMs cerradas.
- `leave_jam` del host lo transfiere; el último en salir cierra la JAM.
- La cola agrega al final, admite duplicados, `move_queue_item` reordena y renumera.
- pgTAP comprueba que `add_queue_item` acepta `youtube`, normaliza ambas duraciones de 0 a `null` y rechaza objetos vacíos, referencias mal formadas y claves adicionales, incluidos objetos con solo `spotify` o con ambas claves. Un rechazo deja intactas la cola y su versión.
- pgTAP comprueba que seleccionar en pausa deja el historial vacío, el primer `playback_play` guarda una entrada con las referencias y la duración del ítem, y pausar y reanudar conserva esa entrada. Cambiar de ítem la cierra. También cubre la selección de un ítem que empieza a sonar de inmediato.
- `advance_if_current` es idempotente.
- La función del cron expulsa a los miembros inactivos.
