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
