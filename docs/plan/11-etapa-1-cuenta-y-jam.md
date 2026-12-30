# Etapa 1 · Cuenta y JAM básica

[← Índice](README.md)

**Meta:** un usuario inicia sesión con Google, crea una JAM y otros entran por código, QR o link, eligiendo antes su modo de escucha.

---

## F1.1 · Login con Google + Supabase

**Objetivo:** autenticación obligatoria (RF-01).
**RF:** RF-01 · **Depende de:** F0.5, F0.6

**Tareas**
- [x] Dependencias aprobadas: `google_sign_in` 7.2.0 y `crypto` 3.0.8 (hash del nonce).
- [x] `features/auth/data/auth_repository.dart`: `signInWithGoogle()` usa `GoogleSignIn` (con `serverClientId = GOOGLE_WEB_CLIENT_ID`) → `idToken` → `supabase.auth.signInWithIdToken(...)`. Además `signOut()` (Google + Supabase) y el stream `sessionChanges`.
- [x] Provider `authSessionProvider` (`Session?`, con valor inmediato al abrir la app).
- [x] `LoginScreen`: botón "Continuar con Google" (según las guías de branding de Google), estados de carga y error, y aviso informativo de que para escuchar hace falta Spotify Premium. Sustituye al aviso de YouTube Music Premium de la spec §12.9.
- [x] Guard en go_router: sin sesión → `/login`; con sesión y en `/login` → `/`. Se preserva la ruta pendiente (ej. `/j/ABC123`) para volver a ella después del login.
- [ ] Exigir la sesión del usuario en [`spotify-search`](01-modelo-datos-supabase.md#edge-function-spotify-search) y retirar la validación temporal de `apikey`. Implementado y probado localmente. Pendientes la publicación y la prueba en el proyecto alojado.
- [x] Logout desde el Inicio.
- [x] Tests: repositorio con mocks; redirect del router con y sin sesión.
- [x] Configurar Google y Supabase con credenciales reales y probar en el teléfono. "Skip nonce check" queda desactivado.

**Notas de implementación**
- Nonce: Google recibe el SHA-256 y Supabase el valor original. `google_sign_in` 7 solo acepta el nonce en `initialize`, que su contrato permite llamar una única vez, así que hay un nonce por proceso y no uno por intento. Supabase compara el hash, pero no guarda los nonces ni los tokens usados: un ID token robado junto con su nonce puede reutilizarse hasta que caduque, aunque se cierre la app y aunque hubiera un nonce por intento. Solo se repite `initialize` si la llamada anterior falló.
- Errores de Google en Android: el plugin no distingue la falta de red (llega como error desconocido) y algunos errores de configuración, como una huella SHA-1 incorrecta, llegan como cancelación. El mensaje general pide revisar la conexión; el de "Sin conexión" aparece cuando falla la llamada a Supabase.
- En debug, si `GOOGLE_WEB_CLIENT_ID` falta o es el valor de ejemplo, el guard no actúa. Con el guard activo, `/dev` da acceso a las pruebas sin sesión. En release el guard siempre actúa y `/dev` no existe.
- Antes de invocar `spotify-search`, la app pide al SDK renovar la sesión si hace falta. Así puede distinguir un fallo temporal de una sesión caducada. Si la función responde `401` con una sesión local, la app pide cerrar sesión y volver a entrar.
- Limitación conocida: si la sesión caduca en una pantalla abierta con `push`, esa ruta se pierde y tras el login se vuelve al inicio.
- Logo: `assets/images/google_g.png` es `g-logo.png` (200×204) sin modificar, publicado en la [guía de marca de Google](https://developers.google.com/identity/branding-guidelines) y descargado el 2026-12-30 de `https://developers.google.com/static/identity/images/g-logo.png`.

**Criterios de aceptación**
- [x] Login real en un Android físico. El 2026-12-30, en un Motorola Edge 60 Fusion con Android 17, el usuario entró con su cuenta y la sesión persistió al reabrir con red y sin ella. Cerrar sesión llevó al login y el cierre se mantuvo al reabrir. Cancelar el selector volvió al login sin error. El inicio de sesión sin red quedó pendiente de probar en el teléfono.
- [ ] Sin sesión no se accede a ninguna pantalla de JAM.
- [ ] El usuario aparece en Supabase → Auth → Users.

---

## F1.2 · Perfil (nombre + foto)

**RF:** RF-02 · **Depende de:** F1.1

**Tareas**
- [ ] Migración `profiles` + trigger `handle_new_user` (insert/update desde `auth.users`) + RLS (ver [01](01-modelo-datos-supabase.md#profiles)).
- [ ] `features/auth/domain/profile.dart` (freezed). Agregar `freezed`, `freezed_annotation`, `json_serializable` y `json_annotation`.
- [ ] `currentProfileProvider`.
- [ ] Widget `UserAvatar` (foto con fallback a las iniciales) reutilizable en participantes y en la cola.
- [ ] Mostrar el nombre y la foto en el Inicio.

**Criterios de aceptación**
- [ ] Tras el primer login existe la fila en `profiles` con nombre y foto de Google.
- [ ] Test pgTAP del trigger.

---

## F1.3 · Migración: JAM y miembros + RPCs

**RF:** RF-03, RF-17 (base), RF-18, RF-20 · **Depende de:** F1.2

**Tareas**
- [ ] Migración con `jams`, `jam_members` y `playback_state` (fila vacía por JAM; el resto de las columnas se usa en la Etapa 3), índices únicos parciales y RLS con `private.is_active_member()`.
- [ ] RPCs: `create_jam`, `get_jam_by_code`, `join_jam`, `leave_jam` (con transferencia de host básica y cierre si queda vacía) y la función interna `_remove_member`.
- [ ] Crear el esquema `private` fuera de la API y aplicar las revocaciones y permisos diferenciados de [las RPC y auxiliares](01-modelo-datos-supabase.md#funciones-rpc).
- [ ] Generador de código: 6 caracteres del alfabeto sin ambiguos, con reintento ante colisión.
- [ ] Publicación Realtime de `jams` y `jam_members`.
- [ ] Modelos freezed: `Jam`, `JamMember`, `ListenMode { remote, primary }`.
- [ ] `features/jam/data/jam_repository.dart` con los métodos RPC tipados y el mapeo de errores a excepciones de dominio.
- [ ] Tests pgTAP: permisos de [RPC, esquema privado y auxiliares](01-modelo-datos-supabase.md#tests-de-base-de-datos), RLS, crear, unirse, salir, transferir host y cerrar.

**Criterios de aceptación**
- [ ] `supabase test db` en verde.
- [ ] Un usuario no puede leer JAMs ajenas ni escribir tablas directamente (probado).
- [ ] `authenticated` lee sus JAMs mediante la política de membresía. `anon` carece de acceso a la auxiliar y a las RPC de la JAM. `_remove_member` es inaccesible para ambos roles y el esquema `private` queda fuera de la API.

---

## F1.4 · Pantallas Inicio y Crear JAM

**RF:** RF-03 · **Depende de:** F1.3

**Tareas**
- [x] `HomeScreen`: saludo con el avatar, botones **Crear JAM** y **Unirse a JAM**, y logout.
- [ ] `CreateJamScreen`: campo de nombre (1–60 caracteres, validación) y botón Crear, que llama `create_jam` y navega a `/jam/:id/invite`.
- [ ] Si el usuario ya tiene una membresía activa en otra JAM: ofrecer "Volver a tu JAM" o salir de ella antes de crear otra. Regla del MVP: **una JAM activa por usuario a la vez**.

**Criterios de aceptación**
- [ ] Crear una JAM deja al usuario en la pantalla Invitar con el código visible.
- [ ] Widget test del formulario (validación).

---

## F1.5 · Pantalla Invitar (código, QR, link, compartir)

**RF:** RF-04 · **Depende de:** F1.4

**Tareas**
- [ ] `flutter pub add qr_flutter share_plus`.
- [ ] Link de invitación: `${INVITE_BASE_URL}/j/<CODE>`.
- [ ] `InviteScreen` (y hoja reutilizable desde la pantalla JAM): código grande con botón copiar, QR del **link** (no solo del código), botón "Compartir" (`Share.share` con un texto tipo "Únete a mi JAM «nombre»: <link> · Código: XXXXXX"; WhatsApp aparece como destino del sistema) y botón "Ir a la JAM".
- [ ] Accesible desde la pantalla JAM en cualquier momento.

**Criterios de aceptación**
- [ ] El QR escaneado con la cámara del sistema muestra el link correcto.
- [ ] Compartir abre el share sheet de Android con el texto completo.

---

## F1.6 · Unirse por código y por QR

**RF:** RF-05 · **Depende de:** F1.3

**Tareas**
- [ ] `flutter pub add mobile_scanner`; permiso de cámara (`AndroidManifest`: `CAMERA`). En iOS, `NSCameraUsageDescription` → FI.3.
- [ ] `JoinScreen`: input de código (6 caracteres, mayúsculas automáticas, se pega desde el portapapeles) y botón "Escanear QR".
- [ ] `QrScanScreen`: acepta QR con el link `…/j/<CODE>` o con el código solo; extrae el código.
- [ ] Con el código: `get_jam_by_code` y luego vista previa (nombre de la JAM, host, número de participantes) → F1.7.
- [ ] Errores: código inexistente, JAM cerrada, permiso de cámara denegado (con explicación y acceso a Ajustes).

**Criterios de aceptación**
- [ ] Un segundo dispositivo entra a la JAM con el código y también con el QR.
- [ ] Tests unitarios del parser de código y link.

---

## F1.7 · Selección de modo de escucha + aviso Premium

**RF:** RF-06 · **Depende de:** F1.6

**Tareas**
- [ ] `ListenModeSheet` (paso obligatorio antes de `join_jam`) con dos opciones claras:
  - **Escuchar desde este dispositivo** (remoto).
  - **Escuchar desde el reproductor principal** (el audio sale de otro teléfono).
- [ ] Recordatorio "Para escuchar necesitas Spotify Premium" (no se verifica, spec §12.9 y §16).
- [ ] Llamar `join_jam(code, mode)` → navegar a `/jam/:id`.
- [ ] El creador también elige su modo al crear la JAM (por defecto: "este dispositivo", que además es el principal).

**Criterios de aceptación**
- [ ] No existe ningún camino para unirse sin elegir un modo.
- [ ] El `listen_mode` queda guardado en `jam_members`.

---

## F1.8 · Android App Links (subdominio gratis)

**RF:** RF-04, RF-05 · **Depende de:** F1.6

**Tareas**
- [ ] Crear el sitio estático `web-links/` y desplegarlo gratis en **Cloudflare Pages** (`<proyecto>.pages.dev`) conectado al repo o con `wrangler pages deploy`.
- [ ] `web-links/.well-known/assetlinks.json` con el package name y los SHA-256 (debug y, en F4.8, release).
- [ ] `web-links/_headers`: `Content-Type: application/json` para `/.well-known/*`.
- [ ] `web-links/j/index.html` (o una regla `_redirects` `/j/* → /j/index.html 200`): página de respaldo que muestra el código leído de la URL, un botón "Abrir en la app" (intenta `ytjam://j/<code>`) e instrucciones para instalar el APK. Sin recolectar datos.
- [ ] `AndroidManifest.xml`: `intent-filter` con `android:autoVerify="true"`, host `<proyecto>.pages.dev` y `pathPrefix="/j/"`. Además un intent-filter con el custom scheme `ytjam://j/…`, que sirve como fallback y se reutiliza en iOS.
- [ ] go_router: la ruta `/j/:code` resuelve lo mismo que el flujo de F1.6 (vista previa → modo → unirse). Si no hay sesión, primero login y después vuelve.
- [ ] Probar con `adb shell am start -a android.intent.action.VIEW -d "https://<proyecto>.pages.dev/j/ABC123"` y verificar con `adb shell pm get-app-links <package>`.

**Criterios de aceptación**
- [ ] Tocar el link en WhatsApp abre la app directo en la vista previa de la JAM (app instalada).
- [ ] Sin la app instalada, el link abre la página de respaldo.
- [ ] Costo: $0 (subdominio `pages.dev`).

---

## F1.9 · Pantalla JAM (esqueleto) + participantes en tiempo real

**RF:** RF-18 (UI de salir) · **Depende de:** F1.7

**Tareas**
- [ ] `JamSession` (Notifier de Riverpod, uno por JAM activa): carga inicial (`jams`, `jam_members` + `profiles`), abre el canal `jam:<id>`, se suscribe a `postgres_changes` de `jams` y `jam_members`, trackea Presence y envía `heartbeat` cada 30 s. Cierra todo en `dispose`.
- [ ] `JamScreen`, layout base: header (nombre de la JAM, botón invitar, menú con salir), zona del player o ahora sonando (placeholder), cola (placeholder) y pestaña o hoja de **Participantes** (avatar, nombre, badge de host, badge de principal, modo de escucha y punto verde de online por Presence).
- [ ] Salir: confirmación → `leave_jam` → Inicio.
- [ ] Al abrir la app con una membresía activa, ofrecer volver a esa JAM.
- [ ] Pausar el heartbeat en segundo plano. Al volver con la membresía activa, reanudarlo y refrescar el estado. Si pasaron más de 90 s desde el último heartbeat y el cron cerró la membresía, volver a entrar con `join_jam` conservando el modo de escucha y luego reanudar el heartbeat y refrescar. Las transferencias de host o dispositivo principal se mantienen. Si la JAM está cerrada, avisar y salir.

**Criterios de aceptación**
- [ ] Con 2 dispositivos: A ve aparecer y desaparecer a B en menos de 2 s al entrar o salir.
- [ ] Si B mata la app, en aproximadamente 90–150 s desaparece de la lista (cron; su job se programa en F4.4 y aquí se puede probar llamando la función a mano).
- [ ] Al volver antes de 90 s desde el último heartbeat, se conserva la membresía y se refresca el estado. Al volver después del timeout y de que el cron cierre la membresía, se prueba el reingreso con el mismo modo de escucha y se mantienen las transferencias. Si el cron cerró la JAM, se muestra el aviso y se vuelve al inicio.
