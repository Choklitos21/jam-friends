# Etapa 4 · Cierre del MVP

[← Índice](README.md)

**Meta:** robustez (host, desconexiones, errores), historial, cumplimiento de YouTube, QA y distribución gratis.

---

## F4.1 · Transferencia de host

**RF:** RF-17 · **Depende de:** F1.9, F3.6

**Tareas**
- [ ] Verificar que `_remove_member` transfiere el host al miembro activo más antiguo (salida voluntaria **y** timeout).
- [ ] RPC `transfer_host` (solo el host) + opción "Hacer host" en el menú del participante.
- [ ] Al recibir el cambio de `jams.host_user_id`: snackbar "Ahora <nombre> es el host" y actualización de los badges.
- [ ] El host sin dispositivo principal sigue administrando (spec §16). No se ata host y principal.
- [ ] Test pgTAP del timeout del host.

**Criterios de aceptación**
- [ ] Si el host sale, otro participante pasa a ser host automáticamente y todos lo ven (spec §15).

---

## F4.2 · Salir y cierre de la JAM

**RF:** RF-18, RF-20 · **Depende de:** F4.1

**Tareas**
- [ ] Salir desde el menú con confirmación. Si era el principal, avisar que la música se detendrá para quienes escuchan desde este dispositivo.
- [ ] Al quedar sin miembros → `closed`. Cualquier intento posterior de abrirla (link o código) muestra "Esta JAM terminó".
- [ ] Al detectar `jams.status = closed` estando dentro (caso borde): pantalla "La JAM terminó" → Inicio.
- [ ] No existe una lista de "mis JAMs" ni la opción de reabrir (RF-20).

**Criterios de aceptación**
- [ ] El último participante sale, el link deja de funcionar y el código se puede reciclar.

---

## F4.3 · Historial

**RF:** RF-19 · **Depende de:** F3.8

**Tareas**
- [ ] Migración `playback_history` + RLS. Copiar `provider_refs` y los metadatos del ítem, incluido `duration_ms`.
- [ ] Abrir y cerrar entradas según el [contrato de historial de las RPC](01-modelo-datos-supabase.md#funciones-rpc), incluido el primer `playback_play` de un ítem seleccionado en pausa.
- [ ] `HistoryScreen` (`/jam/:id/history`): lista cronológica inversa con miniatura, título, artista y hora de inicio, más el botón "Agregar de nuevo a la cola".
- [ ] Reagregar mediante `add_queue_item` usando solo las referencias y los metadatos de la entrada del historial.
- [ ] Tests pgTAP del [ciclo de la entrada del historial](01-modelo-datos-supabase.md#tests-de-base-de-datos) y test del repositorio que reagrega con la copia del historial, incluida la duración.

**Criterios de aceptación**
- [ ] Tras sonar 3 canciones, el historial muestra las 3 en orden mientras la JAM está activa (spec §15).
- [ ] Reagregar desde el historial crea un ítem con las referencias y la duración guardadas, sin consultar el ítem original.

---

## F4.4 · Desconexiones y reconexión

**RF:** RF-16 · **Depende de:** F3.7

**Tareas**
- [ ] Programar el job de `pg_cron` `jam_housekeeping` (cada 1 min) en una migración (ver [01](01-modelo-datos-supabase.md#cron-pg_cron-incluido-en-el-plan-gratuito)).
- [ ] Opcional: respaldo del cron para el avance automático si nadie reporta `ended`.
- [ ] Cliente: escuchar el estado del canal Realtime. Si se cae, mostrar un banner "Reconectando…"; al volver, refetch completo + `ClockSync` + aplicar el estado.
- [ ] Escuchar la conectividad (reintentos con backoff; `connectivity_plus` si hace falta, gratis).
- [ ] Caída del principal: al llegar `primary_device_member_id = null`, banner con "Reproducir aquí" (F3.6).
- [ ] Pruebas: modo avión 30 s, matar la app, cambiar de Wi-Fi a datos y bloquear la pantalla 2 minutos.

**Criterios de aceptación**
- [ ] En todas las pruebas, al volver, el dispositivo converge al estado real en menos de 5 s.
- [ ] Si el principal se cae, la JAM sigue activa y se puede elegir otro (spec §16).

---

## F4.5 · Manejo de errores

**Depende de:** F3.8, F2.3

**Tareas**
- [ ] Consumir el evento de error de `PlayerPort`. Mostrar el aviso y marcar el ítem del evento como no reproducible según [F3.8](13-etapa-3-reproduccion.md#f38--auto-next-y-cola-vacía) o el caso de [referencia ausente](02-sincronizacion.md#referencia-ausente).
- [ ] Cuota agotada (`QUOTA_EXCEEDED`): mensaje claro en Buscar ("Búsqueda no disponible hasta mañana"); la cola y la reproducción siguen funcionando.
- [ ] Límite del usuario (`USER_LIMIT`): mensaje específico.
- [ ] Errores de RPC mapeados a mensajes en español (`NOT_MEMBER`, `JAM_CLOSED`, `STALE_STATE` → refetch silencioso).
- [ ] Token de Supabase expirado o revocado → logout limpio a `/login`.
- [ ] Logging mínimo en debug. No mandar datos a servicios externos de terceros sin decidirlo antes.

**Criterios de aceptación**
- [ ] Ningún error conocido termina en un crash o en una pantalla en blanco.
- [ ] El aviso local por [referencia ausente](02-sincronizacion.md#referencia-ausente) se muestra sin alterar la reproducción compartida.

---

## F4.6 · Checklist de cumplimiento de YouTube

**Depende de:** F3.6

**Tareas** (spec §5.1 y §13; revisar contra las *Required Minimum Functionality* y las *Developer Policies* vigentes)
- [ ] El player siempre es visible cuando suena en este dispositivo, mide ≥200×200 px y no tiene overlays encima.
- [ ] Verificar el cumplimiento de [R1](90-riesgos-y-decisiones-abiertas.md#riesgos) al bloquear la pantalla, salir de la app o minimizarla.
- [ ] No se oculta el branding ni los controles del player; no hay "audio invisible".
- [ ] Los títulos, miniaturas y canales se muestran tal como vienen, sin alterarlos (salvo la decodificación de HTML y el sufijo " - Topic").
- [ ] Hay un link o atribución a YouTube donde se muestran resultados de búsqueda.
- [ ] Cache de metadatos: respetar los plazos de almacenamiento que permitan las políticas (revisar; ajustar el TTL o la limpieza de `search_cache` si hace falta).
- [ ] Pantallas de Términos y Privacidad (textos simples, alojados gratis en `web-links/`) que mencionen el uso de YouTube API Services, con links a los ToS de YouTube y a la Google Privacy Policy.
- [ ] Revisar el comportamiento de autoplay según las reglas del player visible.

**Criterios de aceptación**
- [ ] Checklist completo, con capturas guardadas localmente (sin datos personales).

---

## F4.7 · QA en Android (criterios de la §15)

**Depende de:** F4.1–F4.6

Matriz del MVP con YouTube para ejecutar con **2 dispositivos físicos como mínimo** (idealmente 3) y cuentas de prueba:

- [ ] 1. Login con Google y creación de una JAM con nombre.
- [ ] 2. La JAM genera código, link y QR utilizables.
- [ ] 3. Otro usuario entra por código, **y** por link, **y** por QR.
- [ ] 4. Antes de entrar se elige el modo remoto o el modo principal.
- [ ] 5. La búsqueda devuelve varios resultados con título, artista, imagen y duración.
- [ ] 6. Las canciones van al final de la cola y llegan con sus referencias completas a todos los dispositivos. Cualquier participante puede reordenar y eliminar.
- [ ] 7. Dos participantes controlan play/pause/seek/next y ambos reciben el estado.
- [ ] 8. Quien entra durante una canción comienza en el punto correspondiente.
- [ ] 9. Al terminar una canción, empieza la siguiente automáticamente.
- [ ] 10. Con la cola vacía, la JAM sigue activa y recibe canciones nuevas.
- [ ] 11. Si el host sale, otro participante recibe la titularidad automáticamente.
- [ ] 12. El historial se consulta mientras la JAM está activa y permite volver a agregar una canción con sus referencias.
- [ ] 13. La experiencia funciona en los escenarios validados por el PoC (F0.4).
- [ ] Estrés: 5 participantes durante 20 min, con operaciones simultáneas de cola y controles.
- [ ] Revisión del consumo del Free plan de Supabase y de la cuota de YouTube tras la prueba.

**Criterios de aceptación**
- [ ] Los 13 criterios pasan. Los bugs encontrados se registran y se corrigen o se aceptan explícitamente.

---

## F4.8 · Release Android gratis

**Depende de:** F4.7

**Tareas**
- [ ] Generar el keystore de release (`keytool`), guardarlo **fuera del repo** con un respaldo privado y crear `android/key.properties` (ignorado).
- [ ] `signingConfigs.release` en `android/app/build.gradle.kts`.
- [ ] Agregar el SHA-1 de release al client ID de Android en Google Cloud y el SHA-256 a `assetlinks.json` (redeploy de `web-links/`).
- [ ] `flutter build apk --release --dart-define-from-file=env/prod.json` (o un proyecto Supabase aparte para prod, si se usa el segundo proyecto gratis).
- [ ] Distribución gratis: **Firebase App Distribution** (invitar testers por email) o APK directo.
- [ ] Probar la instalación limpia en un dispositivo que nunca tuvo la app: login, App Link y reproducción.

**Criterios de aceptación**
- [ ] Un tester externo instala, inicia sesión y entra a una JAM por link sin ayuda.

---

## F4.9 · 💲 Publicación en Google Play (opcional, USD 25 de pago único)

**Depende de:** F4.8 · **Solo si se decide pagar la cuenta de Play Console.**

**Tareas**
- [ ] Crear la cuenta de Play Console (USD 25, verificación de identidad).
- [ ] `flutter build appbundle`; configurar Play App Signing y agregar **su** SHA-1 y SHA-256 a Google Cloud y a `assetlinks.json`.
- [ ] Ficha, política de privacidad (URL en `web-links/`), Data Safety y clasificación de contenido.
- [ ] Pista de pruebas interna o cerrada (tener en cuenta los requisitos vigentes de testers para cuentas personales nuevas).

**Criterios de aceptación**
- [ ] La app se instala desde Play en la pista interna.
