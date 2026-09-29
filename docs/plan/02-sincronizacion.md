# 02 · Sincronización de reproducción

[← Índice](README.md)

El servidor guarda el estado; los teléfonos **no** negocian entre sí (spec §7). Meta del MVP: sincronía *perceptible*, no de milisegundos.

## Estado autoritativo

`playback_state` = `{ current_queue_item_id, is_playing, position_ms, reference_time, state_version }`.

Posición esperada en un instante del servidor `t`:

```
if is_playing:  expected = position_ms + (t - reference_time)
else:           expected = position_ms
expected = clamp(expected, 0, duration_ms)
```

## Reloj del servidor (`ClockSync`)

- Al entrar a una JAM y cada 5 minutos: 5 muestras de `rpc('server_now')`.
- Para cada muestra: `rtt = t_recv - t_send` y `offset = server_time - (t_send + rtt/2)`.
- Se queda con el `offset` de la muestra con **menor RTT**.
- `serverNow() = DateTime.now().toUtc() + offset`.
- Es lógica pura y testeable: la fuente de tiempo y la llamada RPC se inyectan.

## Roles de cada dispositivo

| Situación | Monta el player | Reporta `ended` | Corrige drift |
|---|---|---|---|
| Miembro en **modo remoto** | Sí (con audio) | Sí | Sí |
| Miembro en **modo principal** que **es** el dispositivo principal | Sí (con audio) | Sí | Sí (es la referencia real para el grupo) |
| Miembro en **modo principal** que **no** es el dispositivo principal | No; ve la carátula, el progreso calculado y los controles | No | No aplica |

El dispositivo principal por defecto es el del creador (spec §16). Se puede cambiar con `set_primary_device`.

## Aplicar el estado remoto (`PlaybackSyncController`)

Ante cada cambio de `playback_state` recibido (o después de un refetch):

1. Si cambió `current_queue_item_id`: `player.loadVideoById(videoId, startSeconds: expected/1000)`, o `cueVideoById` si `is_playing=false`.
2. Si cambió `is_playing`: `playVideo()` o `pauseVideo()`. Antes de reanudar, `seekTo(expected)`.
3. Si cambió `position_ms` o `reference_time` por un seek: `seekTo(expected)`.
4. Se registra `lastAppliedVersion = state_version`. Los eventos con una versión menor o igual se ignoran.

**Corrección de drift.** Un timer cada 5 s, solo mientras `is_playing` y el player está en estado *playing*: `drift = playerPosition - expected`. Si `|drift| > umbral` (inicial: **2000 ms**, ajustable según F0.4), `seekTo(expected)`. Para no entrar en bucles, se aplica una sola corrección por ventana de 10 s.

**Anti-bucle.** Los eventos del player provocados por la app (`seekTo`, `play` o `pause` aplicados desde un estado remoto) se marcan como `programmatic` y **no** disparan RPC. Solo las acciones del usuario sobre los controles propios de la app llaman RPC.

**Buffering.** Si el player entra en *buffering* por más de 3 s, al salir se recalcula y se hace `seekTo(expected)`.

## Acciones del usuario

| Acción | RPC | UI |
|---|---|---|
| Play | `playback_play` | optimista: ícono inmediato; rollback si falla |
| Pausa | `playback_pause` | optimista |
| ±10 s / arrastrar la barra | `playback_seek(expected ± 10000)` | optimista |
| Siguiente / anterior | `playback_next` / `playback_previous` | spinner breve hasta recibir el nuevo estado |
| Tocar un ítem de la cola | `play_item` | ídem |

Los controles de la app viven **fuera** del área del player: nunca encima (política de YouTube). Los controles nativos del iframe siguen visibles y usables. Si el usuario los usa directamente, se detecta el cambio de estado del player y, si no es `programmatic`, se traduce a la RPC equivalente, así el resto de la JAM se entera.

## Fin de canción

- El player emite `ended` y el cliente llama `advance_if_current(jam, currentItemId)`.
- Varios clientes pueden reportarlo a la vez; la RPC avanza una sola vez gracias a `p_expected_item_id`.
- Si nadie tiene el player montado (todos en modo principal y el principal se cayó), la reproducción se detiene sola: no hay quien reporte `ended`. Se muestra el aviso "Sin dispositivo principal" (spec §16) y el progreso calculado se congela en la duración.
- Respaldo en el servidor (opcional, F4.4): el cron detecta `is_playing` con `expected > duration_ms + 5 s` y llama al avance.

## Join-in-progress

Al entrar: `ClockSync` → fetch de `playback_state` + cola → si `is_playing`, `loadVideoById(videoId, startSeconds: expected)`.

Por las restricciones de autoplay del WebView, si el video no arranca solo, se muestra "Tocar para sincronizar": con un solo toque del usuario se hace play + seek a la posición esperada. La validación de este punto es parte de F0.4.

## Reconexión

Al recuperar el canal Realtime (o al volver del background): refetch completo (`playback_state`, cola, miembros), nuevo `ClockSync` y aplicación del estado como si fuera un join. Nunca se confía en eventos que se hayan perdido.

## Parámetros ajustables (se fijan tras el PoC)

| Parámetro | Inicial | Dónde |
|---|---|---|
| Umbral de drift | 2000 ms | `PlaybackSyncController` |
| Intervalo de chequeo de drift | 5 s | ídem |
| Intervalo de heartbeat | 30 s | `JamSession` |
| Timeout de miembro inactivo | 90 s | cron |
| Umbral de "anterior reinicia" | 3 s | RPC `playback_previous` |
