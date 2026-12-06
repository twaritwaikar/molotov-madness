import { serveStatic } from "./static.ts";

interface Env {
  /** The prepared web build in dist-web (wrangler.jsonc). */
  ASSETS: Fetcher;
}

/**
 * Only requests that match no static file reach the Worker: index.wasm and index.pck, which
 * are stored brotli-compressed, and paths that do not exist.
 */
export default {
  async fetch(request, env, ctx): Promise<Response> {
    try {
      return await serveStatic(request, env.ASSETS, ctx);
    } catch (err) {
      console.error(`${request.method} ${new URL(request.url).pathname} failed`, err);
      return new Response("Internal error", { status: 500 });
    }
  },
} satisfies ExportedHandler<Env>;
