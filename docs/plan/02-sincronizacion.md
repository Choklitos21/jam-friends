# 02 · Sincronización de reproducción

[← Índice](README.md)

El servidor guarda el estado; los teléfonos **no** negocian entre sí (spec §7). Meta del MVP: sincronía *perceptible*, no de milisegundos.

## Estado autoritativo

`playback_state` = `{ current_queue_item_id, is_playing, position_ms, reference_time, state_version }`.

El ítem actual de la cola aporta los metadatos comunes y [`provider_refs`](01-modelo-datos-supabase.md#queue_items). Cada reproductor local resuelve la referencia que le corresponde.

Posición esperada en un instante del servidor `t`:

```
if is_playing:  expected = position_ms + (t - reference_time)
else:           expected = position_ms
expected = max(0, expected)
if duration_ms != null and duration_ms > 0: expected = min(expected, duration_ms)
```

Una duración de 0 se trata como desconocida (`null`).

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

1. Si cambió `current_queue_item_id`, pasar al [`PlayerPort`](13-etapa-3-reproduccion.md#f33--playbacksynccontroller) el ID del ítem, sus referencias, la posición `expected` en ms y si debe iniciar la reproducción según `is_playing`. El adaptador carga la referencia de su proveedor.
2. Si cambió `is_playing`, usar `play()` o `pause()`. Antes de reanudar, usar `seek(expected)`.
3. Si cambió `position_ms` o `reference_time` por un seek, usar `seek(expected)`.
4. Se registra `lastAppliedVersion = state_version`. Los eventos con una versión menor o igual se ignoran.

**Corrección de drift.** Un timer cada 5 s, solo mientras `is_playing` y el player está en estado *playing*: `drift = posición confirmada por PlayerPort - expected`. Si `|drift| > umbral` (inicial: **2000 ms**, ajustable según F0.4), `seek(expected)`. Para no entrar en bucles, se aplica una sola corrección por ventana de 10 s.

**Anti-bucle.** Los eventos del player provocados por la app (`seek`, `play` o `pause` aplicados desde un estado remoto) se marcan como `programmatic` y **no** disparan RPC. Solo las acciones del usuario sobre los controles propios de la app llaman RPC.

**Buffering.** Si el player entra en *buffering* por más de 3 s, al salir se recalcula y se hace `seek(expected)`.

### Referencia ausente

El contrato documentado para YouTube exige la clave `youtube`, así que una referencia ausente solo se contempla como caso defensivo del adaptador. Si falta la referencia del proveedor local, `PlayerPort` detiene el reproductor y descarta la carga anterior y sus eventos pendientes. El ítem queda no disponible para ese participante, que ve un aviso y sigue el estado compartido sin solicitar un avance.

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

- Ante un fin o un error que admite avance, el cliente llama `advance_if_current(jam, event.queueItemId)`. Usa siempre el ID de la carga asociado al evento de `PlayerPort`.
- Varios clientes pueden reportarlo a la vez; la RPC avanza una sola vez gracias a `p_expected_item_id`.
- Si nadie tiene el player montado (todos en modo principal y el principal se cayó), la reproducción se detiene sola: no hay quien reporte `ended`. Se muestra el aviso "Sin dispositivo principal" (spec §16) y el progreso calculado se congela en la duración.
- Respaldo en el servidor (opcional, F4.4): si `is_playing` es verdadero y la duración es conocida, el cron solicita el avance cuando la posición sin acotar cumple `position_ms + (now - reference_time) > duration_ms + 5000`, con la diferencia de tiempos expresada en ms.

## Join-in-progress

Al entrar, sincronizar `ClockSync`, leer `playback_state` y la cola y [aplicar el estado remoto](#aplicar-el-estado-remoto-playbacksynccontroller) a través de `PlayerPort`.

Si `PlayerPort` informa que el autoplay está bloqueado para el ítem actual, se muestra "Tocar para sincronizar". Un toque inicia la reproducción y hace seek a la posición esperada. Este comportamiento del reproductor de YouTube se valida en F0.4.

## Reconexión

Al recuperar el canal Realtime o volver del segundo plano, comprobar primero que la membresía siga activa o se pueda recuperar según [F1.9](11-etapa-1-cuenta-y-jam.md#f19--pantalla-jam-esqueleto--participantes-en-tiempo-real). Con la membresía activa, refrescar `playback_state`, cola y miembros, renovar `ClockSync` y aplicar el estado como al entrar en la JAM.

## Parámetros ajustables (se fijan tras el PoC)

| Parámetro | Inicial | Dónde |
|---|---|---|
| Umbral de drift | 2000 ms | `PlaybackSyncController` |
| Intervalo de chequeo de drift | 5 s | ídem |
| Intervalo de heartbeat | 30 s | `JamSession` |
| Timeout de miembro inactivo | 90 s | cron |
| Umbral de "anterior reinicia" | 3 s | RPC `playback_previous` |
