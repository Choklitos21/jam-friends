# Plan de desarrollo — YouTube Music JAM (MVP v0.1)

Roadmap ejecutable del MVP descrito en `YouTube_Music_JAM_Especificacion_Tecnica_MVP_v2.docx`.
Se trabaja **feature por feature**: cada una tiene tareas con checkbox y criterios de aceptación verificables.

> **Siguiente paso:** [F0.7 · PoC de Spotify en Android](10-etapa-0-setup-y-poc.md#f07--poc-de-spotify-en-android). Las etapas 2–4 y sus contratos aún describen YouTube y se revisarán al cerrar F0.7. Las pruebas en móviles físicos quedan aplazadas hasta indicación del usuario.

## Cómo usar este plan

1. Sigue el orden aprobado y comprueba en el tablero que las dependencias de la siguiente feature estén en `✅`.
2. Cámbiala a `🟨` en el tablero.
3. Abre el archivo de su etapa e implementa sus tareas, marcando cada `- [ ]` como `- [x]`.
4. Verifica los **criterios de aceptación**. Además deben pasar `flutter analyze` y `flutter test`, y también `supabase test db` si la feature toca la base de datos.
5. Cámbiala a `✅` y sigue con la siguiente.

Leyenda: `⬜` pendiente · `🟨` en curso · `✅` hecha · `⛔` bloqueada (anota el motivo) · `💲` opcional con costo (fuera del camino gratuito).

Formato de cada feature: **Objetivo**, **RF** (requisitos funcionales del spec), **Depende de**, **Tareas**, **Archivos**, **Criterios de aceptación**.

## Documentos

| Archivo | Contenido |
|---|---|
| [00-arquitectura.md](00-arquitectura.md) | Decisiones (ADR), stack, auditoría de costos, estructura de carpetas, dependencias, entornos y secretos |
| [01-modelo-datos-supabase.md](01-modelo-datos-supabase.md) | Esquema, RLS, funciones RPC, Realtime, cron y Edge Functions |
| [02-sincronizacion.md](02-sincronizacion.md) | Modelo de reproducción autoritativo, cálculo de posición, drift, modos de escucha |
| [10-etapa-0-setup-y-poc.md](10-etapa-0-setup-y-poc.md) | Setup del proyecto y PoC del reproductor (bloqueante) |
| [11-etapa-1-cuenta-y-jam.md](11-etapa-1-cuenta-y-jam.md) | Login con Google, crear, invitar y unirse a una JAM, participantes |
| [12-etapa-2-cola.md](12-etapa-2-cola.md) | Búsqueda en YouTube y cola colaborativa en tiempo real |
| [13-etapa-3-reproduccion.md](13-etapa-3-reproduccion.md) | Reproducción compartida, modos de escucha, join-in-progress, auto-next |
| [14-etapa-4-cierre-mvp.md](14-etapa-4-cierre-mvp.md) | Transferencia de host, historial, desconexiones, QA, release Android |
| [15-ios-diferido.md](15-ios-diferido.md) | Tareas de iOS que necesitan Mac o CI macOS |
| [90-riesgos-y-decisiones-abiertas.md](90-riesgos-y-decisiones-abiertas.md) | Riesgos, decisiones abiertas y resultados del PoC |

## Resumen de decisiones clave

- **Backend:** Supabase en el plan gratuito (Auth + Postgres + Realtime + Edge Functions + pg_cron). No hay servidor FastAPI propio. Ver ADR-01.
- **Cliente:** Flutter, con Riverpod, go_router y `supabase_flutter`.
- **Reproducción:** Spotify primero, con una canción y una referencia por proveedor según [ADR-08](00-arquitectura.md#adr-08--una-canción-con-una-referencia-por-proveedor).
- **Plataformas:** Android primero. iOS queda diferido hasta tener Mac o CI macOS.
- **Costo:** **cero** para el proyecto. Cada participante aporta la suscripción de su proveedor. Las tiendas (Play USD 25 y Apple USD 99/año) son opcionales `💲`. Ver ADR-07.

## Tablero de progreso

### Etapa 0 — Setup y PoC
| ID | Feature | Estado |
|---|---|---|
| F0.1 | Higiene del repo (git, .gitignore, env, IDs de app) | ✅ |
| F0.2 | Estructura base (carpetas, Riverpod, go_router, theme) | ✅ |
| F0.3 | PoC del player en Android | 🟨 Aplazada. [Resultados del emulador](10-etapa-0-setup-y-poc.md#resultados-en-el-emulador) |
| F0.4 | Pruebas del PoC en dispositivo real con Premium | ⬜ Aplazada |
| F0.5 | Proyecto Supabase (local + cloud dev) | ✅ |
| F0.6 | Google Cloud (OAuth + YouTube Data API) | ⬜ |
| F0.7 | [PoC de Spotify en Android](10-etapa-0-setup-y-poc.md#f07--poc-de-spotify-en-android) | ⬜ |

### Etapa 1 — Cuenta y JAM básica
| ID | Feature | Estado |
|---|---|---|
| F1.1 | Login con Google + Supabase | ⬜ |
| F1.2 | Perfil (nombre + foto) | ⬜ |
| F1.3 | Migración de JAM y miembros + RPCs | ⬜ |
| F1.4 | Pantallas Inicio y Crear JAM | ⬜ |
| F1.5 | Pantalla Invitar (código, QR, link, compartir) | ⬜ |
| F1.6 | Unirse por código y por QR | ⬜ |
| F1.7 | Selección de modo de escucha + aviso Premium | ⬜ |
| F1.8 | Android App Links (subdominio gratis) | ⬜ |
| F1.9 | Pantalla JAM: participantes en tiempo real, Presence y heartbeat | ⬜ |

### Etapa 2 — Cola colaborativa
| ID | Feature | Estado |
|---|---|---|
| F2.1 | Migración de la cola + RPCs + Realtime | ⬜ |
| F2.2 | Edge Function `youtube-search` | ⬜ |
| F2.3 | Pantalla Buscar | ⬜ |
| F2.4 | Agregar canción al final | ⬜ |
| F2.5 | Vista de la cola: reordenar y quitar | ⬜ |
| F2.6 | Consistencia de la cola (versionado + resync) | ⬜ |

### Etapa 3 — Reproducción compartida
| ID | Feature | Estado |
|---|---|---|
| F3.1 | Migración de `playback_state` + RPCs de playback | ⬜ |
| F3.2 | `ClockSync` (offset con el servidor) | ⬜ |
| F3.3 | `PlaybackSyncController` | ⬜ |
| F3.4 | Controles de reproducción | ⬜ |
| F3.5 | Modo remoto (player local sincronizado) | ⬜ |
| F3.6 | Modo dispositivo principal | ⬜ |
| F3.7 | Join-in-progress | ⬜ |
| F3.8 | Auto-next y cola vacía | ⬜ |
| F3.9 | Estados inicial y vacío de la JAM | ⬜ |

### Etapa 4 — Cierre del MVP
| ID | Feature | Estado |
|---|---|---|
| F4.1 | Transferencia de host | ⬜ |
| F4.2 | Salir y cierre de la JAM | ⬜ |
| F4.3 | Historial | ⬜ |
| F4.4 | Desconexiones y reconexión | ⬜ |
| F4.5 | Manejo de errores (embed, cuota, RPC) | ⬜ |
| F4.6 | Checklist de cumplimiento de YouTube | ⬜ |
| F4.7 | QA en Android (criterios de la §15) | ⬜ |
| F4.8 | Release Android gratis (APK firmado + Firebase App Distribution) | ⬜ |
| F4.9 | 💲 Publicación en Google Play (pista interna) | ⬜ |

### iOS (diferido)
| ID | Feature | Estado |
|---|---|---|
| FI.1 | Build de iOS en CI gratis (Codemagic) + simulador | ⬜ |
| FI.2 | Google Sign-In en iOS | ⬜ |
| FI.3 | Permisos y configuración de `Info.plist` | ⬜ |
| FI.4 | PoC del player en WKWebView | ⬜ |
| FI.5 | Deep link en iOS (custom scheme gratis) | ⬜ |
| FI.6 | QA en iOS (criterios de la §15) | ⬜ |
| FI.7 | 💲 Apple Developer: Universal Links + TestFlight | ⬜ |

## Matriz de trazabilidad (RF → features)

| RF | Requisito | Features |
|---|---|---|
| RF-01 | Login con Google obligatorio | F0.6, F1.1 |
| RF-02 | Perfil: nombre + foto | F1.2 |
| RF-03 | Crear JAM con nombre | F1.3, F1.4 |
| RF-04 | Código, link y QR | F1.5, F1.8 |
| RF-05 | Unirse por código, link o QR | F1.6, F1.8, FI.5 |
| RF-06 | Elegir modo de escucha antes de entrar | F1.7 |
| RF-07 | Búsqueda en YouTube con varios resultados | F2.2, F2.3 |
| RF-08 | Metadatos (título, artista, imagen, duración) | F2.2, F2.3 |
| RF-09 | Agregar al final, con quién la agregó | F2.1, F2.4 |
| RF-10 | Duplicados permitidos | F2.1, F2.4 |
| RF-11 | Cualquiera puede quitar | F2.1, F2.5 |
| RF-12 | Cualquiera puede reordenar | F2.1, F2.5 |
| RF-13 | Cualquiera controla la reproducción | F3.1, F3.4 |
| RF-14 | Sincronización + join-in-progress | F3.2, F3.3, F3.5, F3.7 |
| RF-15 | Siguiente canción automática | F3.8 |
| RF-16 | Dispositivo principal + manejo de su pérdida | F3.6, F4.4 |
| RF-17 | Transferencia de host | F1.3, F4.1 |
| RF-18 | Salir en cualquier momento | F1.3, F4.2 |
| RF-19 | Historial de la JAM activa | F4.3 |
| RF-20 | JAM temporal, no reabrible | F1.3, F4.2 |
