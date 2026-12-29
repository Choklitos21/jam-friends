# Etapa 3 · Reproducción compartida

[← Índice](README.md)

**Meta:** todos controlan la reproducción, los dispositivos se mantienen sincronizados, quien llega tarde entra en el segundo correcto y la cola avanza sola.
**Prerrequisito:** F0.4 cerrada (límites del player conocidos). Referencia: [02-sincronizacion.md](02-sincronizacion.md).

---

## F3.1 · Migración de `playback_state` + RPCs de playback

**RF:** RF-13, RF-14 · **Depende de:** F2.1

**Tareas**
- [ ] Completar `playback_state` (columnas de reproducción y versiones) y agregarlo a la publicación Realtime. El estado mantiene `current_queue_item_id` como referencia a la cola.
- [ ] RPCs `playback_play`, `playback_pause`, `playback_seek`, `playback_next`, `playback_previous`, `play_item` y `advance_if_current`. Reutilizar `server_now` de F0.5 para el reloj.
- [ ] `remove_queue_item` del ítem actual → avanza (reusar la lógica de `playback_next`).
- [ ] Modelo freezed `PlaybackState`; `PlaybackRepository`.
- [ ] Tests pgTAP: la posición calculada tras play, pause y seek; next y previous en los bordes (inicio y fin de cola); idempotencia de `advance_if_current`; regla de "anterior reinicia si pasaron más de 3 s".

**Criterios de aceptación**
- [ ] `supabase test db` en verde.

---

## F3.2 · `ClockSync`

**RF:** RF-14 · **Depende de:** F3.1

**Tareas**
- [ ] `lib/core/utils/clock_sync.dart`: 5 muestras de `server_now`, selección por menor RTT, `serverNow()`, re-sincronización cada 5 min y al reconectar.
- [ ] Reloj y RPC inyectables.
- [ ] Unit tests con RTTs simulados y offsets positivos y negativos.

**Criterios de aceptación**
- [ ] Tests en verde; el offset estimado queda a ±50 ms del simulado.

---

## F3.3 · `PlaybackSyncController`

**RF:** RF-14 · **Depende de:** F3.2

**Tareas**
- [ ] Función pura `expectedPositionMs(state, serverNow, durationMs)`. Seguir el [cálculo de posición](02-sincronizacion.md#estado-autoritativo) con duración desconocida.
- [ ] Controller (Riverpod) que combina `PlaybackState` (Realtime) + `QueueItem` actual + `ClockSync` y expone el estado de UI (`nowPlaying`, `expectedPosition` actualizado cada 500 ms, `isPlaying`).
- [ ] Interfaz neutral `PlayerPort`. Recibe el ID del ítem de cola, sus referencias, la posición inicial en ms y la intención de reproducir o dejarlo preparado. Expone play, pause, seek, estado, posición confirmada y duración. Los eventos de fin, error y autoplay bloqueado devuelven el ID del ítem de su carga. El error distingue si admite avance o requiere un aviso local.
- [ ] Lógica de aplicación del estado remoto, anti-bucle (`programmatic`), corrección de drift (umbral de F0.4) y descarte por `state_version`.
- [ ] Unit tests con un fake de `PlayerPort`: carga con ID del ítem, referencias y posición inicial, play/pause, seek, drift por encima y por debajo del umbral, duración 0 equivalente a `null`, eventos viejos ignorados y acciones programáticas sin RPC.

**Criterios de aceptación**
- [ ] El controlador se prueba con un fake de `PlayerPort` sin WebView.

---

## F3.4 · Controles de reproducción

**RF:** RF-13 · **Depende de:** F3.3

**Tareas**
- [ ] `PlaybackControls` **debajo** del player (nunca encima): anterior, −10 s, play/pause, +10 s, siguiente, más una barra de progreso con seek por arrastre.
- [ ] Llamadas RPC con UI optimista y rollback (ver la tabla en [02](02-sincronizacion.md#acciones-del-usuario)).
- [ ] Tocar un ítem de la cola → `play_item`.
- [ ] Deshabilitar controles sin sentido (siguiente sin próximos, etc.).
- [ ] Traducir el uso de los controles nativos del iframe (no programático) a la RPC equivalente.

**Criterios de aceptación**
- [ ] Con 2 dispositivos: cualquiera pausa, reanuda, adelanta o cambia de canción y el otro refleja el cambio en menos de 2 s (spec §15).

---

## F3.5 · Modo remoto

**RF:** RF-14 · **Depende de:** F3.4

**Tareas**
- [ ] `YoutubePlayerAdapter` implementa `PlayerPort` con `youtube_player`. Selecciona `providerRefs.youtube` y encapsula `loadVideoById`, `cueVideoById`, el acceso a `host` y los eventos internos. El PoC fija `youtube_player` en `4.0.3` y `youtube_player_platform_interface` en `0.1.3` porque depende de esas interfaces internas.
  Conservar las garantías del [adaptador del PoC](../../lib/features/player/presentation/player_demo_session.dart) para el ciclo de vida de `host`, la correlación del evento de fin y el filtrado de ticks tardíos. [Pruebas del PoC](../../test/features/player/player_screen_test.dart) · [Issue #1194](https://github.com/sarbagyastha/youtube_player_flutter/issues/1194)
- [ ] Corregir el desfase con la posición confirmada del reproductor. El adaptador convierte la posición inicial de ms a segundos y limita `startSeconds` a la duración conocida de la referencia.
- [ ] En `JamScreen`, si el miembro está en modo `remote`: montar el player visible (≥200×200) en la parte superior.
- [ ] Mantener la pantalla encendida mientras suena, si F0.4 lo requiere (`wakelock_plus`).
- [ ] Manejar buffering (resync al salir) y mostrar "Tocar para sincronizar" al recibir el evento de autoplay bloqueado del ítem actual.
- [ ] Tests del adaptador para selección de `youtube`, carga o preparación en la posición inicial, eventos con el ID de su carga y [referencia ausente](02-sincronizacion.md#referencia-ausente) cuando otro ítem sigue sonando.
- [ ] Prueba con 2 o 3 Android en la misma JAM durante 10 minutos: medir el desfase audible.

**Criterios de aceptación**
- [ ] Los dispositivos suenan en la misma canción con un desfase percibido de ≤ el umbral durante 10 minutos.
- [ ] Pausar en uno pausa todos.
- [ ] El adaptador cumple el [contrato de referencia ausente](02-sincronizacion.md#referencia-ausente) sin reproducir ni emitir el fin del ítem descartado.

---

## F3.6 · Modo dispositivo principal

**RF:** RF-16 · **Depende de:** F3.5

**Tareas**
- [ ] Si el miembro está en modo `primary` y **no** es el principal: sin player. Se muestra la tarjeta "Ahora suena" (carátula, título, artista), el progreso calculado, los controles y el texto "El audio sale de <nombre del principal>".
- [ ] Si **es** el principal (`jams.primary_device_member_id` = su membresía): monta el player como en el modo remoto.
- [ ] Acción "Usar este dispositivo como principal" → `set_primary_device`. Menú del host para asignar el principal a otro miembro.
- [ ] Sin principal (null): banner "No hay dispositivo principal" con el botón "Reproducir aquí" (spec §16).
- [ ] Cambiar el propio modo de escucha dentro de la JAM (`set_listen_mode`): opcional en el MVP, pero barato.
- [ ] Al cambiar el principal: el anterior desmonta el player y el nuevo lo monta y se sincroniza.

**Criterios de aceptación**
- [ ] Con 3 dispositivos (1 principal, 2 en modo principal): solo suena el principal y los otros dos controlan.
- [ ] Transferir el principal mueve el audio al nuevo dispositivo en la posición correcta.

---

## F3.7 · Join-in-progress

**RF:** RF-14 · **Depende de:** F3.5

**Tareas**
- [ ] Al entrar a una JAM con reproducción activa, cargar sus referencias mediante `PlayerPort` según el [flujo de sincronización](02-sincronizacion.md#join-in-progress).
- [ ] Ante autoplay bloqueado del ítem actual, ofrecer "Tocar para sincronizar" con play y seek al valor recalculado.
- [ ] Mismo flujo al volver del background o tras una reconexión.

**Criterios de aceptación**
- [ ] Un usuario que entra a mitad de una canción comienza a ±umbral de la posición de los demás (spec §15).

---

## F3.8 · Auto-next y cola vacía

**RF:** RF-15 · **Depende de:** F3.5

**Tareas**
- [ ] Para fin o error que admite avance, llamar `advance_if_current(jam, event.queueItemId)` con el ID del evento de `PlayerPort`. El adaptador de YouTube clasifica los errores de reproducción 101/150/100/5 como errores que admiten avance. [Fin de canción](02-sincronizacion.md#fin-de-canción)
- [ ] Si no hay siguiente: `is_playing=false`, `current=null` y la UI muestra "La cola terminó · Agrega canciones". La JAM sigue activa.
- [ ] Al agregar una canción con la cola terminada: queda seleccionada y **no** arranca sola (se requiere play), para evitar sorpresas y problemas de autoplay. Anotar si el PoC permite otra cosa.
- [ ] Prueba de fin o error tardío de A después de seleccionar B. La RPC recibe el ID de A y B sigue siendo el ítem actual.

**Criterios de aceptación**
- [ ] Al terminar una canción, la siguiente empieza sola en todos los dispositivos (spec §15).
- [ ] Con 3 dispositivos reportando `ended`, la cola avanza **una** sola vez.
- [ ] Una notificación tardía de otra carga no salta el ítem actual.
- [ ] Con la cola vacía, la JAM sigue activa y acepta canciones nuevas.

---

## F3.9 · Estados inicial y vacío

**RF:** spec §5.2 · **Depende de:** F3.8

**Tareas**
- [ ] JAM recién creada: estado vacío con "Agrega la primera canción" + botón de búsqueda + botón de invitar.
- [ ] Con canciones pero sin reproducir: botón grande "Empezar la JAM" (play del primer ítem).
- [ ] Revisar todos los estados de la tabla del spec §5.2 contra la UI.

**Criterios de aceptación**
- [ ] Cada fila de la tabla del §5.2 del spec se reproduce manualmente y se comporta como se describe.
