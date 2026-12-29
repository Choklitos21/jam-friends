# Etapa 2 · Cola colaborativa

[← Índice](README.md)

**Meta:** cualquiera busca en YouTube, agrega canciones al final y reordena o quita, y todos ven los cambios en tiempo real.

---

## F2.1 · Migración de la cola + RPCs + Realtime

**RF:** RF-09, RF-10, RF-11, RF-12 · **Depende de:** F1.3

**Tareas**
- [ ] Migración `queue_items` (ver [01](01-modelo-datos-supabase.md#queue_items)) + índice `(jam_id, position)` + RLS de lectura.
- [ ] RPCs `add_queue_item`, `remove_queue_item` y `move_queue_item` (con renumeración), todas con bump de `queue_version`. `add_queue_item` valida `p_provider_refs` según el [esquema de la cola](01-modelo-datos-supabase.md#queue_items) y selecciona el primer ítem sin reproducirlo.
- [ ] Publicación Realtime de `queue_items`.
- [ ] Modelo freezed `QueueItem`; `QueueRepository`.
- [ ] Tests pgTAP: agrega al final, duplicados, quitar, mover al inicio, al medio y al final, renumeración, y que quien no es miembro recibe error.
- [ ] pgTAP verifica validación de referencias y permisos de ejecución de las [RPC](01-modelo-datos-supabase.md#funciones-rpc).

**Criterios de aceptación**
- [ ] `supabase test db` en verde.
- [ ] En el flujo de YouTube, la RPC acepta únicamente la referencia `youtube`. Los rechazos dejan intactas la cola y su versión.

---

## F2.2 · Edge Function `youtube-search`

**RF:** RF-07, RF-08 · **Depende de:** F0.6, F0.5

La búsqueda de Spotify se adelantó a [F0.7](10-etapa-0-setup-y-poc.md#f07--poc-de-spotify-en-android) con una función propia, [`spotify-search`](01-modelo-datos-supabase.md#edge-function-spotify-search). Queda fuera de `search_cache` porque sus resultados no se almacenan. Pendiente para Spotify: exigir sesión desde F1.1, definir el límite por usuario y aceptar su referencia en `add_queue_item`. Las tareas siguientes describen solo YouTube.

**Tareas**
- [ ] Migraciones `search_cache` con PK `(provider, query_norm)` y `search_usage` (sin acceso desde el cliente).
- [ ] `supabase functions new youtube-search`; implementación según [01](01-modelo-datos-supabase.md#edge-function-youtube-search): normalización, cache (TTL 24 h), rate-limit por usuario, `search.list` + un `videos.list` agrupado, parseo de duración ISO 8601, decodificación de HTML y limpieza de " - Topic".
- [ ] Respuestas de error tipadas: `USER_LIMIT` (429), `QUOTA_EXCEEDED` (503), `BAD_QUERY` (400).
- [ ] Tests de Deno (`deno test`) con fixtures JSON para parseo de duración, conversión de duración 0 a `null`, normalización, mapeo de la respuesta y aislamiento de la cache por proveedor.
- [ ] `supabase functions serve` en local con `supabase/functions/.env` (ignorado) y `supabase functions deploy youtube-search` en cloud.

**Criterios de aceptación**
- [ ] Buscar la misma consulta dos veces: la segunda no consume cuota (ver el contador en Google Cloud o un log).
- [ ] El resultado incluye los metadatos comunes y un `providerRefs` aceptado por `add_queue_item`.
- [ ] La API key no aparece en ninguna respuesta ni en el código de la app.

---

## F2.3 · Pantalla Buscar

**RF:** RF-07, RF-08 · **Depende de:** F2.2

**Tareas**
- [ ] `SearchRepository` → `supabase.functions.invoke('youtube-search')`. La pantalla trabaja con el modelo neutral de resultado y conserva sus referencias al agregarlo.
- [ ] `SearchController` (Riverpod): debounce de **400 ms**, mínimo 2 caracteres, cancela la búsqueda anterior y además guarda una cache en memoria de la sesión.
- [ ] Solo se busca al **dejar de escribir** o al pulsar "Buscar" en el teclado; nunca una llamada por tecla.
- [ ] `SearchScreen`: campo con autofocus y lista de resultados con miniatura, título, artista y duración (`m:ss`), más los estados vacío, cargando, sin resultados y error (con un mensaje específico para cuota y límite).
- [ ] Widget test con un repositorio falso.

**Criterios de aceptación**
- [ ] Escribir "bad bunny" rápido genera **una** llamada.
- [ ] Cada resultado muestra los 4 metadatos cuando existen (RF-08).

---

## F2.4 · Agregar canción al final

**RF:** RF-09, RF-10 · **Depende de:** F2.1, F2.3

**Tareas**
- [ ] Tocar un resultado (o su botón "+") llama `add_queue_item` con sus metadatos comunes y el mapa `providerRefs` como `p_provider_refs`. Mostrar "Agregada a la cola" y la opción de seguir buscando.
- [ ] Permitir agregar la misma canción varias veces (sin deduplicar).
- [ ] Estado "agregando" en el ítem para evitar dobles toques accidentales (debounce del botón de 1 s, que **no** impide duplicados intencionales).
- [ ] Test del repositorio con un resultado neutral para comprobar los argumentos de `add_queue_item`.

**Criterios de aceptación**
- [ ] La canción aparece al final de la cola en todos los dispositivos, con "agregada por <nombre>" y las referencias del resultado original.
- [ ] Agregar la misma canción dos veces crea dos ítems.

---

## F2.5 · Vista de la cola: reordenar y quitar

**RF:** RF-11, RF-12 · **Depende de:** F2.4

**Tareas**
- [ ] `QueueNotifier`: lista ordenada por `position` que se actualiza con `postgres_changes` (INSERT, y UPDATE de `status` o `position`).
- [ ] `QueueView` con `ReorderableListView`: ítem actual resaltado, los ya reproducidos atenuados y los próximos reordenables arrastrando del handle.
- [ ] Al soltar: se calcula `after_item_id` → `move_queue_item`. Actualización optimista y rollback si falla.
- [ ] Quitar: swipe o menú del ítem → `remove_queue_item`, con opción "Deshacer" en el snackbar (vuelve a agregarlo en su posición).
- [ ] Cada ítem muestra miniatura, título, artista, duración y avatar de quien lo agregó.
- [ ] Botón "Agregar canción" → `/jam/:id/search`.
- [ ] Tests unitarios de `QueueNotifier` (aplicar eventos, orden, optimista y rollback).

**Criterios de aceptación**
- [ ] Al agregar desde un dispositivo, el segundo recibe en un solo evento `INSERT` de `queue_items` el ítem con los metadatos y `provider_refs` completos.
- [ ] Con 2 dispositivos: A mueve y B ve el nuevo orden en menos de 2 s; B quita y A lo ve desaparecer.
- [ ] Cualquier participante (no solo el host) puede mover y quitar.

---

## F2.6 · Consistencia de la cola

**Depende de:** F2.5

**Tareas**
- [ ] Guardar `queue_version` localmente. Ante un evento sospechoso (la versión salta más de 1, o llega un evento de un ítem desconocido), hacer refetch completo de la cola.
- [ ] Al reconectar el canal (`RealtimeSubscribeStatus.subscribed` tras un error) o al volver del background: refetch completo.
- [ ] Prueba manual: modo avión 20 s en B mientras A agrega, mueve y quita. Al volver, B queda idéntico a A.
- [ ] Evaluar si `postgres_changes` alcanza. Si hay problemas de orden o latencia, migrar a `realtime.broadcast_changes` (anotar en riesgos).

**Criterios de aceptación**
- [ ] Tras la prueba de desconexión, la cola de ambos dispositivos es idéntica.
