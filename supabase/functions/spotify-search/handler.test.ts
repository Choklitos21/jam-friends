import assert from "node:assert/strict";
import { test } from "node:test";

import { createHandler } from "./handler.ts";

const API_KEY = "clave-publica-de-prueba";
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
  token?: Reply;
  search?: Reply;
  timeoutMs?: number;
} = {}) {
  const env: Record<string, string | undefined> = {
    SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({
      default: "otra-clave",
      movil: API_KEY,
    }),
    SPOTIFY_CLIENT_ID: CLIENT_ID,
    SPOTIFY_CLIENT_SECRET: CLIENT_SECRET,
    ...options.env,
  };
  const clock = { now: 0 };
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
      if (url === TOKEN_URL) {
        tokenCalls.push(call);
        return options.token?.(call) ?? tokenReply(tokenCalls.length);
      }
      searchCalls.push(call);
      return options.search?.(call) ?? searchReply([TRACK]);
    },
  });
  const search = (q: unknown = QUERY, headers: HeadersInit = { apikey: API_KEY }) =>
    handler(
      new Request("https://ejemplo.test/spotify-search", {
        method: "POST",
        headers,
        body: JSON.stringify({ q }),
      }),
    );
  return { handler, search, clock, tokenCalls, searchCalls, logs };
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
        headers: { apikey: API_KEY },
      }),
    );
    assert.equal(response.headers.get("Allow"), "POST");
    await assertError(response, 405, { code: "METHOD_NOT_ALLOWED" });
  }
  assert.equal(tokenCalls.length, 0);
});

test("rechaza una apikey ausente o incorrecta", async () => {
  const { search, tokenCalls } = setup();
  const attempts: HeadersInit[] = [
    {},
    { apikey: "" },
    { apikey: "incorrecta" },
    { apikey: "default" },
    { Authorization: `Bearer ${API_KEY}` },
  ];
  for (const headers of attempts) {
    await assertError(await search(QUERY, headers), 401, {
      code: "UNAUTHORIZED",
    });
  }
  assert.equal(tokenCalls.length, 0);
});

test("responde 500 si las claves publishable faltan o son inválidas", async () => {
  for (
    const keys of [undefined, "", "no es json", "null", `["${API_KEY}"]`, "12"]
  ) {
    const { search, logs } = setup({
      env: { SUPABASE_PUBLISHABLE_KEYS: keys },
    });
    await assertError(await search(), 500, { code: "INTERNAL_ERROR" });
    assert.deepEqual(logs, [
      "spotify-search invalid publishable keys configuration",
    ]);
  }
  const { search } = setup({ env: { SUPABASE_PUBLISHABLE_KEYS: "{}" } });
  await assertError(await search(), 401, { code: "UNAUTHORIZED" });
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
    new Request("https://ejemplo.test", { method: "POST" }),
  );
  await assertError(response, 500, { code: "INTERNAL_ERROR" });
  assert.deepEqual(logs, ["spotify-search unexpected error"]);
});

test("rechaza por Content-Length sin leer el cuerpo", async () => {
  const { handler, tokenCalls } = setup();
  for (const length of ["4097", "inválido"]) {
    const request = new Request("https://ejemplo.test", {
      method: "POST",
      headers: { apikey: API_KEY },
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
    headers: { apikey: API_KEY },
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
        headers: { apikey: API_KEY },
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
        headers: { apikey: API_KEY },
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
