import assert from "node:assert/strict";
import { test } from "node:test";

import { createHandler } from "./handler.ts";

const API_KEY = "sb_publishable_prueba";
const PROJECT_URL = "https://proyecto.test";
const AUTH_URL = `${PROJECT_URL}/auth/v1/user`;
const USER_ID = "usuario-privado";
const EMAIL = "privado@example.test";
const CLAIMS = {
  iss: `${PROJECT_URL}/auth/v1`,
  aud: "authenticated",
  role: "authenticated",
  exp: 3600,
  sub: USER_ID,
  session_id: "sesion-privada",
  is_anonymous: false,
  email: EMAIL,
};

function jwt(claims: Record<string, unknown> = CLAIMS, signature = "firma-de-prueba") {
  return `eyJhbGciOiJIUzI1NiJ9.${Buffer.from(JSON.stringify(claims)).toString("base64url")}.${signature}`;
}

const SESSION_TOKEN = jwt();
const AUTH_HEADERS = { Authorization: `Bearer ${SESSION_TOKEN}` };
const CLIENT_ID = "cliente-de-prueba";
const CLIENT_SECRET = "secreto-de-prueba";
const QUERY = "consulta privada";
const UPSTREAM_DETAIL = "detalle interno de spotify";
const TOKEN_URL = "https://accounts.spotify.com/api/token";

const TRACK = {
  uri: "spotify:track:pruebaA",
  name: "Canción entrañable",
  artists: [{ name: "Una" }, { name: "Dos" }],
  duration_ms: 200000,
  external_ids: { isrc: "ISRC123" },
  album: { images: [{ url: "https://i.scdn.co/image/prueba" }] },
};

type Call = { url: string; init: RequestInit };
type Reply = (call: Call) => Response | Promise<Response>;

function setup(options: {
  env?: Record<string, string | undefined>;
  auth?: Reply;
  token?: Reply;
  search?: Reply;
  timeoutMs?: number;
} = {}) {
  const env: Record<string, string | undefined> = {
    SUPABASE_URL: PROJECT_URL,
    SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: API_KEY }),
    SPOTIFY_CLIENT_ID: CLIENT_ID,
    SPOTIFY_CLIENT_SECRET: CLIENT_SECRET,
    ...options.env,
  };
  const clock = { now: 0 };
  const authCalls: Call[] = [];
  const tokenCalls: Call[] = [];
  const searchCalls: Call[] = [];
  const logs: string[] = [];
  const handler = createHandler({
    env: (name) => env[name],
    now: () => clock.now,
    log: (message) => logs.push(message),
    timeoutMs: options.timeoutMs,
    fetch: async (url, init) => {
      const call = { url, init };
      if (url === AUTH_URL) {
        authCalls.push(call);
        return options.auth?.(call) ?? (
          bearer(call) === AUTH_HEADERS.Authorization
            ? Response.json({ id: USER_ID, email: EMAIL, is_anonymous: false })
            : Response.json({ code: "bad_jwt" }, { status: 403 })
        );
      }
      if (url === TOKEN_URL) {
        tokenCalls.push(call);
        return options.token?.(call) ?? tokenReply(tokenCalls.length);
      }
      searchCalls.push(call);
      return options.search?.(call) ?? searchReply([TRACK]);
    },
  });
  const search = (q: unknown = QUERY, headers: HeadersInit = AUTH_HEADERS) =>
    handler(
      new Request("https://ejemplo.test/spotify-search", {
        method: "POST",
        headers,
        body: JSON.stringify({ q }),
      }),
    );
  return { handler, search, clock, authCalls, tokenCalls, searchCalls, logs };
}

function tokenReply(number: number): Response {
  return Response.json({
    access_token: `token-${number}`,
    token_type: "Bearer",
    expires_in: 3600,
  });
}

function searchReply(items: unknown[]): Response {
  return Response.json({ tracks: { items } });
}

function bearer(call: Call): string | null {
  return new Headers(call.init.headers).get("Authorization");
}

function hang(call: Call): Promise<Response> {
  return new Promise((_, reject) => {
    const alive = setTimeout(() => {}, 5000);
    call.init.signal!.addEventListener("abort", () => {
      clearTimeout(alive);
      reject(call.init.signal!.reason);
    });
  });
}

async function assertError(
  response: Response,
  status: number,
  body: Record<string, unknown>,
) {
  assert.equal(response.status, status);
  assert.deepEqual(await response.json(), body);
}

test("rechaza otros métodos", async () => {
  const { handler, tokenCalls } = setup();
  for (const method of ["GET", "PUT", "OPTIONS"]) {
    const response = await handler(
      new Request("https://ejemplo.test", {
        method,
        headers: AUTH_HEADERS,
      }),
    );
    assert.equal(response.headers.get("Allow"), "POST");
    await assertError(response, 405, { code: "METHOD_NOT_ALLOWED" });
  }
  assert.equal(tokenCalls.length, 0);
});

test("rechaza cabecera ausente o mal formada y clave publishable como token", async () => {
  const { handler, authCalls, tokenCalls, searchCalls, logs } = setup();
  for (const headers of [
    {},
    { Authorization: SESSION_TOKEN },
    { Authorization: `Basic ${SESSION_TOKEN}` },
    { Authorization: `Bearer ${API_KEY}` },
    { Authorization: "Bearer aaa.bbb.ccc" },
    { Authorization: `Bearer ${SESSION_TOKEN}, Bearer ${SESSION_TOKEN}` },
  ]) {
    const request = new Request(PROJECT_URL, { method: "POST", headers, body: "sin leer" });
    await assertError(await handler(request), 401, { code: "UNAUTHORIZED" });
    assert.equal(request.bodyUsed, false);
  }
  assert.deepEqual(logs, []);
  assert.equal(authCalls.length, 0);
  assert.equal(tokenCalls.length, 0);
  assert.equal(searchCalls.length, 0);
});

for (const [label, claims] of Object.entries({
  caducado: { exp: 0 },
  "sin exp": { exp: undefined },
  "exp no numérico": { exp: "inválido" },
  emisor: { iss: "https://otro.test/auth/v1" },
  audiencia: { aud: "otro" },
  "aud en array incorrecto": { aud: ["otro"] },
  "aud en array múltiple": { aud: ["authenticated", "otro"] },
  rol: { role: "service_role" },
  anónimo: { is_anonymous: true },
  "sin sesión": { session_id: "" },
})) {
  test(`rechaza JWT: ${label}`, async () => {
    const { search, authCalls, tokenCalls, searchCalls, logs } = setup();
    await assertError(await search(QUERY, {
      Authorization: `Bearer ${jwt({ ...CLAIMS, ...claims })}`,
    }), 401, { code: "UNAUTHORIZED" });
    assert.deepEqual(logs, ["spotify-search auth claims rejected"]);
    assert.equal(authCalls.length, 0);
    assert.equal(tokenCalls.length, 0);
    assert.equal(searchCalls.length, 0);
  });
}

test("Auth rechaza una firma inválida antes de consumir el cuerpo", async () => {
  const { handler, authCalls, tokenCalls, searchCalls } = setup();
  const request = new Request(PROJECT_URL, {
    method: "POST",
    headers: { Authorization: `Bearer ${jwt(CLAIMS, "firma-alterada")}` },
    body: "sin leer",
  });
  await assertError(await handler(request), 401, { code: "UNAUTHORIZED" });
  assert.equal(request.bodyUsed, false);
  assert.equal(authCalls.length, 1);
  assert.equal(tokenCalls.length, 0);
  assert.equal(searchCalls.length, 0);
});

test("acepta una sesión verificada y usa su propia clave para Auth", async () => {
  const { search, authCalls, tokenCalls, searchCalls } = setup();
  const response = await search(QUERY, { ...AUTH_HEADERS, apikey: "ignorada" });
  assert.equal(response.status, 200);
  const headers = new Headers(authCalls[0]!.init.headers);
  assert.equal(headers.get("apikey"), API_KEY);
  assert.equal(headers.get("Authorization"), AUTH_HEADERS.Authorization);
  assert.equal(authCalls[0]!.init.redirect, "error");
  assert.equal(tokenCalls.length, 1);
  assert.equal(searchCalls.length, 1);
  const output = await response.text();
  for (const secret of [SESSION_TOKEN, USER_ID, EMAIL, QUERY]) {
    assert.ok(!output.includes(secret));
  }
});

test("acepta aud como array con solo authenticated", async () => {
  const { search, authCalls, searchCalls } = setup({
    auth: () => Response.json({ id: USER_ID, is_anonymous: false }),
  });
  const response = await search(QUERY, {
    Authorization: `Bearer ${jwt({ ...CLAIMS, aud: ["authenticated"] })}`,
  });
  assert.equal(response.status, 200);
  assert.equal(authCalls.length, 1);
  assert.equal(searchCalls.length, 1);
});

test("rechaza si el id verificado por Auth difiere del sub", async () => {
  const { search, tokenCalls } = setup({
    auth: () => Response.json({ id: "otro-usuario", is_anonymous: false }),
  });
  await assertError(await search(), 401, { code: "UNAUTHORIZED" });
  assert.equal(tokenCalls.length, 0);
});

for (const [status, code] of [[401, "invalid_api_key"], [404, "user_not_found"]] as const) {
  test(`Auth HTTP ${status} devuelve 503 y registra solo el fallo fijo`, async () => {
    const { search, tokenCalls, logs } = setup({
      auth: () => Response.json({ code, message: `${SESSION_TOKEN} ${EMAIL}` }, { status }),
    });
    await assertError(await search(), 503, { code: "AUTH_UNAVAILABLE" });
    assert.equal(tokenCalls.length, 0);
    assert.deepEqual(logs, ["spotify-search auth verification unavailable"]);
  });
}

for (const variable of ["SUPABASE_URL", "SUPABASE_PUBLISHABLE_KEYS"]) {
  test(`sin ${variable} devuelve 503 antes de llamar a Auth o Spotify`, async () => {
    const { search, authCalls, tokenCalls, logs } = setup({ env: { [variable]: undefined } });
    await assertError(await search(), 503, { code: "AUTH_UNAVAILABLE" });
    assert.equal(authCalls.length, 0);
    assert.equal(tokenCalls.length, 0);
    assert.deepEqual(logs, ["spotify-search auth missing configuration"]);
  });
}

test("rechaza una sesión si Auth indica que el usuario es anónimo", async () => {
  const { search, tokenCalls } = setup({
    auth: () => Response.json({ id: USER_ID, is_anonymous: true }),
  });
  await assertError(await search(), 401, { code: "UNAUTHORIZED" });
  assert.equal(tokenCalls.length, 0);
});

test("distingue los fallos temporales y el vencimiento de Auth", async () => {
  for (const auth of [
    () => Response.json({ detail: `${SESSION_TOKEN} ${USER_ID} ${EMAIL} ${QUERY}` }, { status: 500 }),
    () => Promise.reject(new Error(`${SESSION_TOKEN} ${USER_ID} ${EMAIL} ${QUERY}`)),
    () => new Response("inválida"),
    () => Response.json({}),
    hang,
  ]) {
    const { handler, logs, tokenCalls, searchCalls } = setup({ auth, timeoutMs: 10 });
    const request = new Request(PROJECT_URL, {
      method: "POST",
      headers: AUTH_HEADERS,
      body: JSON.stringify({ q: QUERY }),
    });
    await assertError(await handler(request), 503, { code: "AUTH_UNAVAILABLE" });
    assert.equal(request.bodyUsed, false);
    assert.equal(tokenCalls.length, 0);
    assert.equal(searchCalls.length, 0);
    assert.deepEqual(logs, ["spotify-search auth verification unavailable"]);
  }
});

test("usa la clave anon incorporada cuando falta la publishable", async () => {
  const { search, authCalls } = setup({
    env: { SUPABASE_PUBLISHABLE_KEYS: undefined, SUPABASE_ANON_KEY: "anon-de-prueba" },
  });
  assert.equal((await search()).status, 200);
  assert.equal(new Headers(authCalls[0]!.init.headers).get("apikey"), "anon-de-prueba");
});

test("registra un error inesperado sin sus datos", async () => {
  const logs: string[] = [];
  const handler = createHandler({
    env: () => {
      throw new Error(CLIENT_SECRET);
    },
    fetch: () => Promise.reject(new Error()),
    now: () => 0,
    log: (message) => logs.push(message),
  });
  const response = await handler(
    new Request("https://ejemplo.test", { method: "POST", headers: AUTH_HEADERS }),
  );
  await assertError(response, 500, { code: "INTERNAL_ERROR" });
  assert.deepEqual(logs, ["spotify-search unexpected error"]);
});

test("rechaza por Content-Length sin leer el cuerpo", async () => {
  const { handler, tokenCalls } = setup();
  for (const length of ["4097", "inválido"]) {
    const request = new Request("https://ejemplo.test", {
      method: "POST",
      headers: AUTH_HEADERS,
      body: JSON.stringify({ q: QUERY }),
    });
    const get = request.headers.get.bind(request.headers);
    request.headers.get = (name) =>
      name === "Content-Length" ? length : get(name);
    await assertError(await handler(request), 400, { code: "BAD_QUERY" });
    assert.equal(request.bodyUsed, false);
  }
  assert.equal(tokenCalls.length, 0);
});

test("deja de leer un cuerpo sin cabecera al superar 4 KB", async () => {
  const { handler, tokenCalls } = setup();
  let chunks = 0;
  let cancelled = false;
  const body = new ReadableStream({
    pull(controller) {
      chunks++;
      controller.enqueue(new Uint8Array(1024).fill(32));
    },
    cancel() {
      cancelled = true;
    },
  });
  const init = {
    method: "POST",
    headers: AUTH_HEADERS,
    body,
    duplex: "half",
  };
  const response = await handler(new Request("https://ejemplo.test", init));
  await assertError(response, 400, { code: "BAD_QUERY" });
  assert.ok(cancelled);
  assert.ok(chunks <= 7);
  assert.equal(tokenCalls.length, 0);
});

test("acepta 4 KB exactos y rechaza un byte más", async () => {
  const { handler } = setup();
  const json = JSON.stringify({ q: QUERY });
  for (const [size, status] of [[4096, 200], [4097, 400]]) {
    const response = await handler(
      new Request("https://ejemplo.test", {
        method: "POST",
        headers: AUTH_HEADERS,
        body: json.padEnd(size),
      }),
    );
    assert.equal(response.status, status);
  }
});

test("valida la consulta", async () => {
  const { search, handler, tokenCalls } = setup();
  for (const q of ["", " a ", "a".repeat(101), 12, null, undefined, ["ab"]]) {
    const response = q === undefined ? await handler(
      new Request("https://ejemplo.test", {
        method: "POST",
        headers: AUTH_HEADERS,
        body: "no es json",
      }),
    ) : await search(q);
    await assertError(response, 400, { code: "BAD_QUERY" });
  }
  assert.equal(tokenCalls.length, 0);
});

test("normaliza la consulta y construye las peticiones a Spotify", async () => {
  const { search, tokenCalls, searchCalls } = setup();
  assert.equal((await search("  café \n\t &  música ")).status, 200);
  assert.equal((await search("ab")).status, 200);
  assert.equal((await search("ñ".repeat(100))).status, 200);

  const tokenCall = tokenCalls[0];
  assert.equal(tokenCall.init.method, "POST");
  assert.equal(tokenCall.init.body, "grant_type=client_credentials");
  assert.equal(
    bearer(tokenCall),
    `Basic ${btoa(`${CLIENT_ID}:${CLIENT_SECRET}`)}`,
  );
  const url = new URL(searchCalls[0].url);
  assert.equal(url.origin + url.pathname, "https://api.spotify.com/v1/search");
  assert.deepEqual(Object.fromEntries(url.searchParams), {
    q: "café & música",
    type: "track",
    limit: "10",
    market: "CO",
  });
  assert.equal(bearer(searchCalls[0]), "Bearer token-1");
});

test("responde 500 genérico si faltan los secrets", async () => {
  for (const name of ["SPOTIFY_CLIENT_ID", "SPOTIFY_CLIENT_SECRET"]) {
    const { search, tokenCalls } = setup({ env: { [name]: undefined } });
    await assertError(await search(), 500, { code: "INTERNAL_ERROR" });
    assert.equal(tokenCalls.length, 0);
  }
});

test("reutiliza el token hasta un minuto antes de caducar", async () => {
  const { search, clock, tokenCalls, searchCalls } = setup();
  await search();
  clock.now = 3540 * 1000 - 1;
  await search();
  assert.equal(tokenCalls.length, 1);
  clock.now = 3540 * 1000;
  await search();
  assert.equal(tokenCalls.length, 2);
  assert.deepEqual(searchCalls.map(bearer), [
    "Bearer token-1",
    "Bearer token-1",
    "Bearer token-2",
  ]);
});

test("las peticiones simultáneas comparten la petición de token", async () => {
  const { search, tokenCalls, searchCalls } = setup();
  const responses = await Promise.all([search(), search(), search()]);
  assert.deepEqual(responses.map((response) => response.status), [200, 200, 200]);
  assert.equal(tokenCalls.length, 1);
  assert.equal(searchCalls.length, 3);
});

test("un fallo al pedir el token no bloquea la siguiente búsqueda", async () => {
  let attempts = 0;
  const { search } = setup({
    token: () =>
      ++attempts === 1 ? new Response(null, { status: 500 }) : tokenReply(2),
  });
  await assertError(await search(), 502, { code: "UPSTREAM_ERROR" });
  assert.equal((await search()).status, 200);
});

test("renueva el token una vez ante un 401", async () => {
  const { search, tokenCalls, searchCalls } = setup({
    search: (call) =>
      bearer(call) === "Bearer token-1"
        ? new Response(null, { status: 401 })
        : searchReply([TRACK]),
  });
  const responses = await Promise.all([search(), search()]);
  assert.deepEqual(responses.map((response) => response.status), [200, 200]);
  assert.equal(tokenCalls.length, 2);
  assert.equal(searchCalls.length, 4);
});

test("no renueva por segunda vez si el 401 continúa", async () => {
  const { search, tokenCalls, searchCalls } = setup({
    search: () => new Response(null, { status: 401 }),
  });
  await assertError(await search(), 502, { code: "UPSTREAM_ERROR" });
  assert.equal(tokenCalls.length, 2);
  assert.equal(searchCalls.length, 2);
});

for (const stage of ["token", "search"] as const) {
  test(`distingue los dos tipos de 429 en ${stage} sin reintentar`, async () => {
    const cases = [
      { reason: "QUOTA_EXCEEDED", status: 503, code: "QUOTA_EXCEEDED" },
      { reason: undefined, status: 429, code: "RATE_LIMITED" },
    ];
    for (const { reason, status, code } of cases) {
      for (
        const retryAfter of ["12", null, "Wed, 21 Oct 2026 07:28:00 GMT"]
      ) {
        const setupResult = setup({
          [stage]: () =>
            Response.json({ error: { status: 429, reason } }, {
              status: 429,
              headers: retryAfter ? { "Retry-After": retryAfter } : {},
            }),
        });
        const response = await setupResult.search();
        const expected = retryAfter === "12" ? "12" : null;
        assert.equal(response.headers.get("Retry-After"), expected);
        await assertError(response, status, {
          code,
          ...(expected ? { retryAfter: 12 } : {}),
        });
        const calls = stage === "token"
          ? setupResult.tokenCalls
          : setupResult.searchCalls;
        assert.equal(calls.length, 1);
      }
    }
  });

  test(`vence por tiempo en ${stage}`, async () => {
    const { search } = setup({ [stage]: hang, timeoutMs: 10 });
    await assertError(await search(), 502, { code: "UPSTREAM_ERROR" });
  });

  test(`rechaza una respuesta inválida en ${stage}`, async () => {
    const replies: Reply[] = [
      () => new Response("no es json"),
      () => Response.json(null),
      () => Response.json({}),
      () => Response.json({ access_token: "", expires_in: 3600, tracks: {} }),
      () => Response.json({ access_token: "token", expires_in: "3600" }),
    ];
    for (const reply of replies) {
      const { search, logs } = setup({ [stage]: reply });
      await assertError(await search(), 502, { code: "UPSTREAM_ERROR" });
      assert.equal(logs.length, 1);
      assert.match(
        logs[0],
        new RegExp(`^spotify-search ${stage} (invalid response|request failed)$`),
      );
    }
  });
}

test("devuelve el resultado neutral con y sin ISRC o imagen", async () => {
  const { search } = setup({
    search: () =>
      searchReply([
        TRACK,
        null,
        { ...TRACK, uri: "spotify:episode:pruebaB" },
        {
          uri: "spotify:track:pruebaC",
          name: "Otra",
          artists: [{ name: "Tres" }],
          duration_ms: 0,
          external_ids: {},
          album: { images: [] },
        },
      ]),
  });
  const response = await search();
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), [
    {
      providerRefs: {
        spotify: {
          id: "pruebaA",
          uri: "spotify:track:pruebaA",
          durationMs: 200000,
          isrc: "ISRC123",
        },
      },
      title: "Canción entrañable",
      artist: "Una, Dos",
      imageUrl: "https://i.scdn.co/image/prueba",
      durationMs: 200000,
    },
    {
      providerRefs: {
        spotify: {
          id: "pruebaC",
          uri: "spotify:track:pruebaC",
          durationMs: null,
        },
      },
      title: "Otra",
      artist: "Tres",
      imageUrl: null,
      durationMs: null,
    },
  ]);
});

test("devuelve una lista vacía si no hay resultados o solo hay nulos", async () => {
  for (const items of [[], [null, null]]) {
    const { search, logs } = setup({ search: () => searchReply(items) });
    const response = await search();
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), []);
    assert.deepEqual(logs, []);
  }
});

test("responde 502 si se descartan todos los elementos", async () => {
  const { search, logs } = setup({
    search: () => searchReply([null, { ...TRACK, uri: "otra:forma" }]),
  });
  await assertError(await search(), 502, { code: "UPSTREAM_ERROR" });
  assert.deepEqual(logs, ["spotify-search search invalid response"]);
});

test("ningún error ni registro filtra datos privados", async () => {
  const failures: Reply[] = [400, 401, 403, 429, 500].map((status) => () =>
    Response.json({
      error: { message: `${UPSTREAM_DETAIL} ${CLIENT_SECRET} token-1` },
    }, { status })
  );
  failures.push(() => {
    throw new Error(`${UPSTREAM_DETAIL} ${CLIENT_SECRET} ${QUERY} token-1`);
  });
  const secrets = [
    API_KEY,
    CLIENT_ID,
    CLIENT_SECRET,
    btoa(`${CLIENT_ID}:${CLIENT_SECRET}`),
    QUERY,
    UPSTREAM_DETAIL,
    "token-1",
    "token-2",
  ];
  for (const stage of ["token", "search"]) {
    for (const failure of failures) {
      const { search, logs } = setup({ [stage]: failure });
      const response = await search();
      assert.ok(response.status >= 400);
      const output = [
        await response.text(),
        JSON.stringify([...response.headers]),
        ...logs,
      ].join("\n");
      assert.ok(logs.length > 0);
      for (const secret of secrets) {
        assert.ok(!output.includes(secret), `${stage} filtró un dato privado`);
      }
    }
  }
});
