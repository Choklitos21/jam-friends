const TOKEN_URL = "https://accounts.spotify.com/api/token";
const SEARCH_URL = "https://api.spotify.com/v1/search";
const MARKET = "CO";
const RESULT_LIMIT = "10";
const MIN_QUERY_LENGTH = 2;
const MAX_QUERY_LENGTH = 100;
const MAX_BODY_BYTES = 4096;
const TOKEN_MARGIN_MS = 60_000;
const DEFAULT_TIMEOUT_MS = 5_000;

type ErrorCode =
  | "METHOD_NOT_ALLOWED"
  | "UNAUTHORIZED"
  | "AUTH_UNAVAILABLE"
  | "BAD_QUERY"
  | "INTERNAL_ERROR"
  | "QUOTA_EXCEEDED"
  | "RATE_LIMITED"
  | "UPSTREAM_ERROR";

type Stage = "token" | "search";

type Dependencies = {
  env: (name: string) => string | undefined;
  fetch: (url: string, init: RequestInit) => Promise<Response>;
  now: () => number;
  log: (message: string) => void;
  timeoutMs?: number;
};

type SearchResult = {
  providerRefs: {
    spotify: {
      id: string;
      uri: string;
      durationMs: number | null;
      isrc?: string;
    };
  };
  title: string;
  artist: string;
  imageUrl: string | null;
  durationMs: number | null;
};

class SearchError extends Error {
  readonly status: number;
  readonly code: ErrorCode;
  readonly retryAfter: number | null;

  constructor(status: number, code: ErrorCode, retryAfter: number | null = null) {
    super(code);
    this.status = status;
    this.code = code;
    this.retryAfter = retryAfter;
  }
}

function field(value: unknown, key: string): unknown {
  return typeof value === "object" && value !== null
    ? (value as Record<string, unknown>)[key]
    : undefined;
}

function nonEmptyString(value: unknown): string | null {
  return typeof value === "string" && value.length > 0 ? value : null;
}

function errorResponse(error: SearchError): Response {
  const headers: Record<string, string> = {};
  if (error.status === 405) headers["Allow"] = "POST";
  if (error.retryAfter !== null) {
    headers["Retry-After"] = String(error.retryAfter);
  }
  return Response.json(
    {
      code: error.code,
      ...(error.retryAfter === null ? {} : { retryAfter: error.retryAfter }),
    },
    { status: error.status, headers },
  );
}

function bearerToken(request: Request): { token: string; claims: unknown } {
  const authorization = request.headers.get("Authorization");
  const token = authorization?.match(
    /^Bearer ([A-Za-z0-9_-]+\.([A-Za-z0-9_-]+)\.[A-Za-z0-9_-]+)$/i,
  );
  if (token) {
    try {
      const bytes = Uint8Array.from(
        atob(token[2]!.replace(/-/g, "+").replace(/_/g, "/")),
        (byte) => byte.charCodeAt(0),
      );
      return {
        token: token[1]!,
        claims: JSON.parse(new TextDecoder().decode(bytes)),
      };
    } catch {
      throw new SearchError(401, "UNAUTHORIZED");
    }
  }
  throw new SearchError(401, "UNAUTHORIZED");
}

function authApiKey(env: Dependencies["env"]): string | null {
  let defaultKey: unknown;
  try {
    defaultKey = field(
      JSON.parse(env("SUPABASE_PUBLISHABLE_KEYS") ?? "{}"),
      "default",
    );
  } catch {
    defaultKey = null;
  }
  return nonEmptyString(defaultKey) ??
    nonEmptyString(env("SUPABASE_PUBLISHABLE_KEY")) ??
    nonEmptyString(env("SUPABASE_ANON_KEY"));
}

async function requireUser(
  request: Request,
  { env, fetch, now, log, timeoutMs = DEFAULT_TIMEOUT_MS }: Dependencies,
): Promise<void> {
  const { token, claims } = bearerToken(request);
  const url = env("SUPABASE_URL");
  const apiKey = authApiKey(env);
  if (!url || !apiKey) {
    log("spotify-search auth missing configuration");
    throw new SearchError(503, "AUTH_UNAVAILABLE");
  }
  const issuer = `${url.replace(/\/+$/, "")}/auth/v1`;
  const audience = field(claims, "aud");
  const expiresAt = field(claims, "exp");
  const userId = nonEmptyString(field(claims, "sub"));
  if (
    field(claims, "iss") !== issuer ||
    !(audience === "authenticated" ||
      Array.isArray(audience) && audience.length === 1 &&
        audience[0] === "authenticated") ||
    field(claims, "role") !== "authenticated" ||
    field(claims, "is_anonymous") !== false ||
    !userId || !nonEmptyString(field(claims, "session_id")) ||
    typeof expiresAt !== "number" || !Number.isFinite(expiresAt) ||
    expiresAt <= now() / 1000
  ) {
    log("spotify-search auth claims rejected");
    throw new SearchError(401, "UNAUTHORIZED");
  }

  try {
    const response = await fetch(`${url.replace(/\/+$/, "")}/auth/v1/user`, {
      method: "GET",
      headers: { apikey: apiKey, Authorization: `Bearer ${token}` },
      redirect: "error",
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (response.status === 403) {
      await response.body?.cancel();
      throw new SearchError(401, "UNAUTHORIZED");
    }
    if (response.status === 200) {
      const user: unknown = await response.json();
      const verifiedId = nonEmptyString(field(user, "id"));
      if (!verifiedId) throw new Error("invalid Auth response");
      if (verifiedId !== userId || field(user, "is_anonymous") === true) {
        throw new SearchError(401, "UNAUTHORIZED");
      }
      return;
    } else {
      await response.body?.cancel();
    }
  } catch (error) {
    if (error instanceof SearchError) throw error;
  }
  log("spotify-search auth verification unavailable");
  throw new SearchError(503, "AUTH_UNAVAILABLE");
}

async function readBody(request: Request): Promise<unknown> {
  const declaredBytes = Number(request.headers.get("Content-Length") ?? 0);
  if (!request.body || !(declaredBytes <= MAX_BODY_BYTES)) return null;
  const reader = request.body.getReader();
  const decoder = new TextDecoder();
  let receivedBytes = 0;
  let text = "";
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) return JSON.parse(text + decoder.decode());
      receivedBytes += value.byteLength;
      if (receivedBytes > MAX_BODY_BYTES) {
        await reader.cancel();
        return null;
      }
      text += decoder.decode(value, { stream: true });
    }
  } catch {
    return null;
  }
}

async function readQuery(request: Request): Promise<string> {
  const body = await readBody(request);
  const input = field(body, "q");
  const query = typeof input === "string"
    ? input.trim().replace(/\s+/g, " ")
    : "";
  const length = [...query].length;
  if (length < MIN_QUERY_LENGTH || length > MAX_QUERY_LENGTH) {
    throw new SearchError(400, "BAD_QUERY");
  }
  return query;
}

function readRetryAfter(response: Response): number | null {
  const value = response.headers.get("Retry-After");
  return value !== null && /^\d+$/.test(value) ? Number(value) : null;
}

function parseTrack(item: unknown): SearchResult | null {
  const uri = nonEmptyString(field(item, "uri"));
  const id = uri?.match(/^spotify:track:([a-zA-Z0-9]+)$/)?.[1];
  const title = nonEmptyString(field(item, "name"));
  const artists = field(item, "artists");
  if (!uri || !id || !title || !Array.isArray(artists)) return null;

  const duration = field(item, "duration_ms");
  const durationMs = Number.isInteger(duration) && (duration as number) > 0
    ? duration as number
    : null;
  const isrc = nonEmptyString(field(field(item, "external_ids"), "isrc"));
  const images = field(field(item, "album"), "images");
  const imageUrl = Array.isArray(images)
    ? nonEmptyString(field(images[0], "url"))
    : null;

  return {
    providerRefs: {
      spotify: { id, uri, durationMs, ...(isrc ? { isrc } : {}) },
    },
    title,
    artist: artists
      .map((artist) => nonEmptyString(field(artist, "name")))
      .filter((name) => name !== null)
      .join(", "),
    imageUrl: imageUrl?.startsWith("https://") ? imageUrl : null,
    durationMs,
  };
}

export function createHandler(
  dependencies: Dependencies,
): (request: Request) => Promise<Response> {
  const { env, now, log, timeoutMs = DEFAULT_TIMEOUT_MS } = dependencies;
  let cachedToken: { value: string; expiresAt: number } | null = null;
  let pendingToken: Promise<string> | null = null;

  async function callSpotify(
    stage: Stage,
    url: string,
    init: RequestInit,
  ): Promise<{ status: number; body: unknown }> {
    try {
      const response = await dependencies.fetch(url, {
        ...init,
        redirect: "error",
        signal: AbortSignal.timeout(timeoutMs),
      });
      if (response.ok) {
        return { status: response.status, body: await response.json() };
      }
      log(`spotify-search ${stage} HTTP ${response.status}`);
      if (response.status === 429) {
        const retryAfter = readRetryAfter(response);
        const body: unknown = await response.json().catch(() => null);
        throw field(field(body, "error"), "reason") === "QUOTA_EXCEEDED"
          ? new SearchError(503, "QUOTA_EXCEEDED", retryAfter)
          : new SearchError(429, "RATE_LIMITED", retryAfter);
      }
      await response.body?.cancel();
      return { status: response.status, body: null };
    } catch (error) {
      if (error instanceof SearchError) throw error;
      log(`spotify-search ${stage} request failed`);
      throw new SearchError(502, "UPSTREAM_ERROR");
    }
  }

  function invalidResponse(stage: Stage, status: number): SearchError {
    if (status < 300) log(`spotify-search ${stage} invalid response`);
    return new SearchError(502, "UPSTREAM_ERROR");
  }

  async function requestToken(credentials: string): Promise<string> {
    const { status, body } = await callSpotify("token", TOKEN_URL, {
      method: "POST",
      headers: {
        Authorization: `Basic ${credentials}`,
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body: "grant_type=client_credentials",
    });
    const value = nonEmptyString(field(body, "access_token"));
    const expiresIn = field(body, "expires_in");
    if (!value || typeof expiresIn !== "number" || !(expiresIn > 0)) {
      throw invalidResponse("token", status);
    }
    cachedToken = {
      value,
      expiresAt: now() + expiresIn * 1000 - TOKEN_MARGIN_MS,
    };
    return value;
  }

  function getToken(
    credentials: string,
    rejectedToken?: string,
  ): Promise<string> {
    if (
      cachedToken && cachedToken.value !== rejectedToken &&
      now() < cachedToken.expiresAt
    ) {
      return Promise.resolve(cachedToken.value);
    }
    pendingToken ??= requestToken(credentials).finally(() => {
      pendingToken = null;
    });
    return pendingToken;
  }

  function searchTracks(query: string, token: string) {
    const parameters = new URLSearchParams({
      q: query,
      type: "track",
      limit: RESULT_LIMIT,
      market: MARKET,
    });
    return callSpotify("search", `${SEARCH_URL}?${parameters}`, {
      method: "GET",
      headers: { Authorization: `Bearer ${token}` },
    });
  }

  async function search(
    query: string,
    credentials: string,
  ): Promise<SearchResult[]> {
    const token = await getToken(credentials);
    let response = await searchTracks(query, token);
    if (response.status === 401) {
      response = await searchTracks(query, await getToken(credentials, token));
    }
    const items = field(field(response.body, "tracks"), "items");
    if (!Array.isArray(items)) throw invalidResponse("search", response.status);
    const tracks = items.map(parseTrack).filter((track) => track !== null);
    if (tracks.length === 0 && items.some((item) => item !== null)) {
      throw invalidResponse("search", response.status);
    }
    return tracks;
  }

  return async (request) => {
    try {
      if (request.method !== "POST") {
        throw new SearchError(405, "METHOD_NOT_ALLOWED");
      }
      await requireUser(request, dependencies);
      const query = await readQuery(request);
      const clientId = env("SPOTIFY_CLIENT_ID");
      const clientSecret = env("SPOTIFY_CLIENT_SECRET");
      if (!clientId || !clientSecret) {
        log("spotify-search missing configuration");
        throw new SearchError(500, "INTERNAL_ERROR");
      }
      return Response.json(
        await search(query, btoa(`${clientId}:${clientSecret}`)),
      );
    } catch (error) {
      if (error instanceof SearchError) return errorResponse(error);
      log("spotify-search unexpected error");
      return errorResponse(new SearchError(500, "INTERNAL_ERROR"));
    }
  };
}
