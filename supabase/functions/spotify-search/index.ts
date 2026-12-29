import { createHandler } from "./handler.ts";

Deno.serve(createHandler({
  env: (name) => Deno.env.get(name),
  fetch: (url, init) => fetch(url, init),
  now: () => Date.now(),
  log: (message) => console.error(message),
}));
