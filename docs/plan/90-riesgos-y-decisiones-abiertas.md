# 90 · Riesgos, decisiones abiertas y resultados del PoC

[← Índice](README.md)

## Riesgos

| # | Riesgo | Impacto | Mitigación | Estado |
|---|---|---|---|---|
| R1 | Las políticas de la API de YouTube prohíben reproducir en segundo plano y separar el audio del vídeo. [Guía de políticas](https://developers.google.com/youtube/terms/developer-policies-guide), [Políticas de la API](https://developers.google.com/youtube/terms/developer-policies) | Alto: requiere el reproductor visible en primer plano | Comprobar que la reproducción se detiene al perder visibilidad en F0.4/FI.4 y comunicar el requisito en la UI | Abierto |
| R2 | El reproductor incrustado de YouTube podría no usar la sesión del participante ni aplicar las ventajas de Premium | Medio | Verificar la sesión y el comportamiento con anuncios en [F0.4](10-etapa-0-setup-y-poc.md#f04--validación-del-poc-en-un-dispositivo-real-con-premium) | Abierto |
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
| R14 | La política de Spotify puede impedir las salas con varios proveedores | Alto para las salas mixtas | Esperar la [confirmación escrita de Spotify](#dirección-de-producto-2026-12-29) | Abierto |
| R15 | Spotify Personal admite al propietario Premium y hasta cinco usuarios añadidos a mano. Las apps Personal de una cuenta comparten cuotas cuyos grupos y límites no se publican. [Niveles de acceso](https://developer.spotify.com/documentation/web-api/concepts/access-tiers) · [Cuotas](https://developer.spotify.com/documentation/web-api/concepts/rate-limits) | Limita la prueba y la capacidad de búsqueda | Validar acceso y registrar respuestas de cuota en F0.7 | Abierto |
| R16 | El SDK de Android de Spotify sigue en beta. La última release en el repositorio oficial es App Remote `v0.8.0`, de julio de 2023. El candidato Flutter `spotify_sdk` es comunitario. [SDK de Android](https://developer.spotify.com/documentation/android) · [Releases](https://github.com/spotify/android-sdk/releases) · [Paquete Flutter](https://pub.dev/packages/spotify_sdk) | Compatibilidad con Android y la app oficial | Comprobar compilación, descargas y reproducción en F0.7 | Abierto |
| R17 | La versión publicada de [`spotify-search`](01-modelo-datos-supabase.md#edge-function-spotify-search) permite usar la clave publishable para agotar la cuota de Spotify | La búsqueda deja de funcionar hasta que Spotify libere la cuota | Validar la sesión con Supabase Auth antes de buscar. Una cuenta autenticada aún puede consumir cuota | Mitigación implementada y probada localmente. Cierre pendiente de publicar y validar en el proyecto alojado |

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
| Sustituir `youtube_player_iframe` por `youtube_player` 4.0.3 en F0.3 | El paquete anterior quedó sin mantenimiento y el autor designó a `youtube_player` como su sucesor. [Guía de migración](https://pub.dev/packages/youtube_player/versions/4.0.3) |

## Dirección de producto (2026-12-29)

El objetivo es escuchar música sincronizada con la cuenta y suscripción propias de cada participante. El orden de proveedores está decidido en [ADR-08](00-arquitectura.md#adr-08--una-canción-con-una-referencia-por-proveedor). Queda pendiente la confirmación escrita de Spotify para salas mixtas. La sección III de la política publicada para el 7 de enero de 2027 restringe la integración con streams o contenido de otro servicio. Nuestra interpretación es que la cláusula puede cubrir una sala mixta aunque cada participante reproduzca desde su propia cuenta. [Spotify Developer Policy](https://developer.spotify.com/policy)

Se descarta Apple Music porque no se pagará el Apple Developer Program.

El diseño para YouTube usa la API pública y su reproductor oficial. Queda por comprobar el acceso a la cuenta y las ventajas de Premium en el reproductor incrustado ([R2](#riesgos)). No encontramos una API oficial pública de YouTube Music para buscar en su catálogo y reproducir. [Catálogo de APIs de YouTube](https://developers.google.com/youtube/apis)

[F0.7 · PoC de Spotify en Android](10-etapa-0-setup-y-poc.md#f07--poc-de-spotify-en-android)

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

**Verificación de [R1](#riesgos) en dispositivo físico:** _pendiente_
**Umbral de drift definitivo:** _pendiente_
