# 90 · Riesgos, decisiones abiertas y resultados del PoC

[← Índice](README.md)

## Riesgos

| # | Riesgo | Impacto | Mitigación | Estado |
|---|---|---|---|---|
| R1 | El player embebido no reproduce en segundo plano ni con la pantalla bloqueada (en especial en iOS) | Alto: la app debe quedar abierta | PoC F0.4/FI.4; por defecto la app requiere primer plano + wakelock; comunicarlo en la UI | Abierto |
| R2 | El WebView no usa la sesión de YouTube Premium (anuncios, cortes) | Medio | Validar en F0.4; Premium queda como requisito informativo; no prometer "sin anuncios" | Abierto |
| R3 | Cuota de YouTube: 10.000 unidades/día ≈ 100 búsquedas nuevas por día | Alto con muchos usuarios | Cache compartida de 24 h, debounce, `videoEmbeddable`, tope por usuario; pedir extensión (requiere auditoría, gratis) si el uso crece | Abierto |
| R4 | Autoplay bloqueado al cambiar de canción o en el join-in-progress | Medio | CTA "Tocar para sincronizar"; validar en F0.4 | Abierto |
| R5 | Latencia u orden de Realtime insuficientes | Medio | Versionado + refetch; alternativa `broadcast_changes`; si nada alcanza, reconsiderar el backend dedicado (ADR-01) | Abierto |
| R6 | Nadie reporta `ended` (todos sin player) | Bajo | Respaldo del cron (F4.4); aviso de "sin principal" | Abierto |
| R7 | El proyecto Free de Supabase se pausa tras 7 días sin actividad | Bajo en desarrollo, medio en demos | Reactivar desde el dashboard antes de una demo; usar la app al menos semanalmente | Abierto |
| R8 | Políticas de YouTube (RMF, branding, cache de metadatos) | Alto: pueden revocar el acceso a la API | Checklist F4.6; no ocultar el player; revisar la política de almacenamiento | Abierto |
| R9 | Sin Mac: no se puede validar iOS | Alto para iOS | Codemagic Free + simulador; conseguir un Mac para las pruebas en dispositivo | Abierto |
| R10 | Videos no embebibles o restringidos por región | Medio | `videoEmbeddable=true` en la búsqueda + salto automático (F4.5) | Abierto |
| R11 | Consent de Google en modo Testing: máximo 100 usuarios de prueba | Bajo en el MVP | Agregar los testers a mano; pasar a producción (scopes básicos, sin verificación) cuando haga falta | Abierto |
| R12 | Tiendas con costo (Play USD 25, Apple USD 99/año) | — | Fuera del camino gratuito; F4.9 y FI.7 opcionales | Aceptado |
| R13 | `youtube_player` es reciente y el PoC depende de `host` y eventos internos que pueden cambiar | Medio | Fijar las versiones validadas y aislar la integración detrás de `PlayerPort` en F3.5 | Abierto |
| R14 | Las políticas y los costos de los proveedores pueden impedir una JAM multiservicio centrada en audio | Alto para la evolución del producto | Resolver la [dirección de producto](#dirección-de-producto-2026-12-29-pendiente-de-decisión) antes de ampliar el MVP y mantener `PlayerPort` neutral | Abierto |

## Decisiones abiertas del spec (§16) — decisión aplicada

| Tema | Decisión para el MVP | Dónde |
|---|---|---|
| Dispositivo principal | Por defecto es el del creador; se puede transferir | F1.3, F3.6 |
| Caída del principal | La JAM sigue activa; aviso + "Reproducir aquí" | F3.6, F4.4 |
| Host sin dispositivo principal | El host sigue administrando; los roles están separados | F4.1 |
| Desfase máximo | Umbral inicial de 2000 ms, se ajusta tras F0.4 | F0.4, [02](02-sincronizacion.md) |
| Premium | Se muestra como requisito; no se verifica | F1.1, F1.7 |

## Decisiones propias de este plan

| Decisión | Motivo |
|---|---|
| Supabase en lugar de FastAPI | Pedido del usuario + costo cero + menos infraestructura (ADR-01) |
| Una JAM activa por usuario a la vez | Simplifica la UI y la sesión; el spec no pide múltiples |
| Agregar con la cola terminada **no** reproduce solo | Evita problemas de autoplay y sorpresas |
| Sin dominio propio (`*.pages.dev`) | Costo cero |
| Solo reproducción en primer plano (por defecto) | Pendiente de F0.4 |
| Sustituir `youtube_player_iframe` por `youtube_player` 4.0.3 en F0.3 | El paquete anterior quedó sin mantenimiento y el autor designó a `youtube_player` como su sucesor. [Guía de migración](https://pub.dev/packages/youtube_player/versions/4.0.3) |

## Dirección de producto (2026-12-29, pendiente de decisión)

El usuario confirmó que la app es solo de música. Cada participante usa su propia cuenta y suscripción de pago a Spotify o YouTube Music, con el mismo proveedor que los demás o uno distinto. La app ofrece una interfaz común, busca canciones disponibles en todos los proveedores de la sala y coordina su reproducción sincronizada en el proveedor de cada participante.

Se descarta Apple Music porque no se pagará el Apple Developer Program.

| Servicio | Qué limita | Fuente oficial |
|---|---|---|
| YouTube y YouTube Music | Al usar la API de YouTube, se prohíbe separar el audio del vídeo, reproducir en segundo plano y ocultar o bloquear funciones del reproductor. El vídeo del reproductor oficial debe quedar visible. No encontramos una API oficial pública de YouTube Music para buscar en el catálogo y reproducir. Queda por comprobar en [F0.4](10-etapa-0-setup-y-poc.md#f04--validación-del-poc-en-un-dispositivo-real-con-premium) si el reproductor incrustado aplica las ventajas de Premium. | [Guía de políticas](https://developers.google.com/youtube/terms/developer-policies-guide), [Políticas de la API](https://developers.google.com/youtube/terms/developer-policies), [Catálogo de APIs](https://developers.google.com/youtube/apis) |
| Spotify | La política publicada entra en vigor el 7 de enero de 2027. La sección III prohíbe crear productos «integrated with streams or any other content from another service». Reproducir desde cada cuenta evita el caso de una sola fuente para varios oyentes. Nuestra interpretación es que la cláusula de integración probablemente sigue afectando a una sala que combine Spotify y YouTube. Hace falta confirmación escrita de Spotify. La sección IV reserva el streaming de música a Premium y al uso no comercial. En la Web API, Personal admite al propietario, que necesita Premium, y hasta cinco usuarios añadidos manualmente. Business exige una empresa registrada, verificación y aprobación. El SDK de Android está en beta y controla la app de Spotify instalada. | [Política, secciones III y IV](https://developer.spotify.com/policy), [Niveles de acceso](https://developer.spotify.com/documentation/web-api/concepts/access-tiers), [SDK de Android](https://developer.spotify.com/documentation/android) |

**Emparejamiento.** Spotify restauró `external_ids` en marzo de 2026. El campo puede incluir el ISRC y la referencia de `Get Track` para Personal lo marca como obsoleto. Sin un equivalente confirmado en la API pública de YouTube, habría que emparejar por título, artista y duración, con riesgo de confundir versiones, directos y remixes. [Cambios de marzo de 2026](https://developer.spotify.com/documentation/web-api/references/changes/march-2026), [Get Track](https://developer.spotify.com/personal/documentation/web-api/reference/get-track), [Recurso de vídeos de YouTube](https://developers.google.com/youtube/data/reference/rest/v3/videos)

**Diseño.** La cola y el estado compartido deberían resolver una canción con una referencia por proveedor. Hoy [`playback_state`](01-modelo-datos-supabase.md#playback_state) apunta a [`queue_items`](01-modelo-datos-supabase.md#queue_items), que guarda `youtube_video_id`. El [historial](01-modelo-datos-supabase.md#playback_history) copia ese ID y [`add_queue_item`](01-modelo-datos-supabase.md#funciones-rpc) recibe `p_video_id`. La [sincronización del estado](02-sincronizacion.md#aplicar-el-estado-remoto-playbacksynccontroller) y la [entrada a mitad de canción](02-sincronizacion.md#join-in-progress) cargan por `videoId`. La [búsqueda de F2.2](12-etapa-2-cola.md#f22--edge-function-youtube-search), que hoy devuelve `videoId`, y [`PlayerPort` (F3.3)](13-etapa-3-reproduccion.md#f33--playbacksynccontroller) deben ser neutrales respecto al proveedor.

Queda _pendiente_ decidir el orden de los proveedores y cómo proceder ante la restricción de Spotify. El alcance del MVP se mantiene hasta resolverlo.

## Resultados del PoC (llenar en F0.4 / FI.4)

| Prueba | Android (sin Premium) | Android (Premium) | iOS |
|---|---|---|---|
| load / play / pause / seek | | | |
| Detección de `ended` + auto-siguiente | | | |
| Autoplay tras el cambio de canción | | | |
| `startSeconds` en el join (¿arranca solo?) | | | |
| Pantalla bloqueada | | | |
| Segundo plano | | | |
| Anuncios | | | |
| Latencia de seek (ms) | | | |
| Error 101/150 detectado | | | |
| Batería/datos en 30 min | | | |

**Decisión de segundo plano:** _pendiente_
**Umbral de drift definitivo:** _pendiente_
