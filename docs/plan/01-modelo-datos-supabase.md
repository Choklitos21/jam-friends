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
| id | uuid PK | identidad del ítem (permite duplicados del mismo video, RF-10) |
| jam_id | uuid → jams | |
| youtube_video_id | text | |
| title, artist | text | `artist` = nombre del canal si no hay otro dato |
| image_url | text null | |
| duration_ms | int null | |
| added_by | uuid → profiles | RF-09 |
| position | numeric not null | orden fraccional: agregar = `max+1`; mover = punto medio entre vecinos |
| status | text check in ('queued','removed') | los ítems quitados no se borran (auditoría básica) |
| created_at | timestamptz | |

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
| youtube_video_id, title, artist, image_url | copia de los metadatos | |
| started_at | timestamptz | cuando el ítem pasa a ser el actual y está sonando |
| ended_at | timestamptz null | al cambiar de ítem |

### `search_cache`
| Columna | Tipo | Notas |
|---|---|---|
| query_norm | text PK | minúsculas, trim, espacios colapsados |
| results | jsonb | lista de `{videoId,title,artist,imageUrl,durationMs}` |
| fetched_at | timestamptz | TTL de 24 h: los catálogos cambian poco y la cuota es escasa |

### `search_usage` (rate-limit)
| Columna | Tipo | Notas |
|---|---|---|
| user_id | uuid | |
| day | date | |
| count | int | tope diario por usuario (ej. 30 búsquedas que llegan a YouTube; las que salen de la cache no cuentan) |

## RLS

- Todas las tablas tienen RLS habilitado.
- `profiles`: `select` para usuarios autenticados sobre perfiles que comparten una JAM activa con ellos, y sobre el propio.
- `jams`, `jam_members`, `queue_items`, `playback_state`, `playback_history`: `select` solo si existe una membresía activa del usuario en esa `jam_id`. Conviene una función auxiliar `is_active_member(jam_id)` (`security definer`, `stable`).
- **Ninguna** política de `insert`, `update` ni `delete` para `authenticated`. Todo pasa por RPC.
- `search_cache` y `search_usage`: sin acceso desde el cliente; solo la Edge Function con el service role.

## Funciones RPC

Todas son `security definer`, con `set search_path = public` y `grant execute … to authenticated`. Devuelven el estado relevante para evitar un fetch adicional. Los errores usan códigos legibles (`raise exception 'JAM_NOT_FOUND'`, `NOT_MEMBER`, `STALE_STATE`, `INVALID_CODE`…).

| RPC | Efecto | Feature |
|---|---|---|
| `create_jam(p_name text) → jams` | Genera un código único; crea `jams`, la membresía del creador (`listen_mode='remote'` por defecto; el creador puede cambiarlo), `playback_state` vacío, host = creador y principal = la membresía del creador | F1.3 |
| `get_jam_by_code(p_code text) → {id,name,host_name,member_count}` | Vista previa antes de unirse; no requiere membresía | F1.3 |
| `join_jam(p_code text, p_listen_mode text) → jams` | Crea o reactiva la membresía. Error si la JAM está cerrada o no existe | F1.3 |
| `leave_jam(p_jam_id uuid)` | Marca `left_at`. Si era host, lo transfiere al miembro activo más antiguo. Si era principal, pone `primary_device_member_id = null`. Si no quedan miembros, `status='closed'` y `is_playing=false` | F1.3 / F4.1 / F4.2 |
| `heartbeat(p_jam_id uuid)` | `last_seen_at = now()` | F1.9 |
| `set_listen_mode(p_jam_id, p_mode)` | Cambia el modo del miembro | F3.6 |
| `add_queue_item(p_jam_id, p_video_id, p_title, p_artist, p_image_url, p_duration_ms) → queue_items` | Inserta al final. Si no hay ítem actual, lo selecciona sin reproducir (`is_playing=false`) | F2.1 |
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
| `server_now() → timestamptz` | Para calcular el offset de reloj | F3.1 |

**Control optimista.** Las RPC de play/pause/seek reciben `p_expected_version`. Si no coincide con `state_version`, **se aplican igual** cuando la intención es inequívoca (play y pause son idempotentes); en seek lanzan `STALE_STATE` y el cliente refresca. Así se evitan pausas "fantasma" por carreras sin frustrar a los usuarios.

**Historial dentro de las RPC.** Cada vez que cambia `current_queue_item_id`, la misma transacción cierra la entrada abierta de `playback_history` (`ended_at=now()`) y, si el nuevo ítem empieza a sonar, abre otra (F4.3).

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

- `POST /functions/v1/youtube-search` con body `{ "q": "..." }`. Requiere el JWT del usuario (verificación por defecto de Supabase).
- Flujo:
  1. Normaliza `q` y exige al menos 2 caracteres.
  2. Si hay un hit en `search_cache` dentro del TTL, lo devuelve.
  3. Revisa `search_usage` del usuario. Si superó el tope, responde `429 {code:"USER_LIMIT"}`.
  4. Llama `search.list` con `part=snippet&type=video&videoEmbeddable=true&videoCategoryId=10&maxResults=10&q=…&key=$YOUTUBE_API_KEY` (100 unidades).
  5. Llama **una sola vez** `videos.list` con `part=contentDetails,snippet&id=<ids separados por coma>` (1 unidad) para traer las duraciones ISO 8601, que se convierten a ms.
  6. Guarda el resultado en la cache y lo devuelve: `[{videoId,title,artist,imageUrl,durationMs}]`.
- Errores: si YouTube responde `403 quotaExceeded`, la función devuelve `503 {code:"QUOTA_EXCEEDED"}` y la app muestra "Búsqueda no disponible por hoy".
- `title` y `artist`: se decodifican las entidades HTML. `artist` = `snippet.channelTitle`, sin el sufijo " - Topic".
- `videoEmbeddable=true` reduce los errores 101/150 del player.

## Tests de base de datos

`supabase test db` con pgTAP en `supabase/tests/`:
- Las RLS impiden leer JAMs ajenas y cualquier escritura directa.
- `create_jam` genera un código válido y único; `join_jam` rechaza JAMs cerradas.
- `leave_jam` del host lo transfiere; el último en salir cierra la JAM.
- La cola agrega al final, admite duplicados, `move_queue_item` reordena y renumera.
- `advance_if_current` es idempotente.
- La función del cron expulsa a los miembros inactivos.
