/**
 * Serves the Godot web export. Ordinary files are served by Workers Static Assets before the
 * Worker runs. Files that scripts/prepare-web.mjs stored brotli-compressed (index.wasm is about
 * 40 MB raw, over the 25 MiB per-file limit) or split into parts have no plain copy, so their
 * requests fall through to the Worker, which serves them from the manifest.
 */

export const MANIFEST_PATH = "/precompressed.json";

/** One entry of precompressed.json, keyed by URL path (e.g. "/index.wasm"). */
export interface ServedFile {
  /** Content-Type of the original file. */
  type: string;
  /** Encoding of the stored bytes. */
  encoding: "br" | "identity";
  /** Total stored bytes (sum of all parts). */
  size: number;
  /** Quoted strong ETag of the stored bytes. */
  etag: string;
  /** "public, max-age=31536000, immutable" for files in game/<build id>/, else "no-cache". */
  cacheControl?: string;
  /** Asset paths whose concatenation is the stored file. */
  parts: string[];
}

export interface Manifest {
  version: 1;
  /** True when dist-web holds the "no web build yet" page instead of an export. */
  placeholder: boolean;
  /** Content hash of the engine files; they are served from /game/<build>/. */
  build?: string;
  files: Record<string, ServedFile>;
}

const ASSET_ORIGIN = "https://assets.local";

export async function serveStatic(request: Request, assets: Fetcher, ctx: ExecutionContext): Promise<Response> {
  if (request.method === "GET" || request.method === "HEAD") {
    const file = (await readManifest(assets))?.files[new URL(request.url).pathname];
    if (file) return serveFile(request, assets, ctx, file);
  }
  return assets.fetch(request);
}

async function readManifest(assets: Fetcher): Promise<Manifest | null> {
  // Read per request (only requests that matched no asset get here), so it is never stale.
  const response = await assets.fetch(ASSET_ORIGIN + MANIFEST_PATH);
  if (!response.ok) {
    await response.body?.cancel();
    return null;
  }
  try {
    return await response.json<Manifest>();
  } catch (err) {
    console.error(`static: ${MANIFEST_PATH} is not valid JSON`, err);
    return null;
  }
}

async function serveFile(request: Request, assets: Fetcher, ctx: ExecutionContext, file: ServedFile): Promise<Response> {
  const headers = new Headers({
    "Content-Type": file.type,
    // Engine files live under a per-build path (game/<build id>/) and never change. Anything
    // else is revalidated on every load; the ETag makes that a cheap 304.
    "Cache-Control": file.cacheControl ?? "no-cache",
    ETag: file.etag,
    Vary: "Accept-Encoding",
    "X-Content-Type-Options": "nosniff",
  });
  if (etagMatches(request.headers.get("If-None-Match"), file.etag)) {
    return new Response(null, { status: 304, headers });
  }
  const passThrough = file.encoding === "identity" || acceptsEncoding(request, file.encoding);
  if (passThrough && file.encoding !== "identity") headers.set("Content-Encoding", file.encoding);
  if (request.method === "HEAD") return new Response(null, { headers });

  const first = await assets.fetch(ASSET_ORIGIN + file.parts[0]);
  if (!first.ok || !first.body) {
    await first.body?.cancel();
    return new Response("Web build is incomplete; run prepare-web and deploy again.", { status: 500 });
  }
  // A FixedLengthStream gives the response a Content-Length and fails if the parts' total
  // size is not what the manifest promised.
  const { readable, writable } = new FixedLengthStream(file.size);
  ctx.waitUntil(copyParts(assets, file.parts, first, writable));
  if (passThrough) return new Response(readable, { headers, encodeBody: "manual" });
  // The browser cannot decode brotli (rare: some browsers on plain-http localhost). Decode
  // here. That costs CPU time, which the Free plan's 10 ms limit may not cover, but HTTPS
  // browsers always accept br.
  return new Response(readable.pipeThrough(new DecompressionStream("brotli")), { headers });
}

async function copyParts(assets: Fetcher, parts: string[], first: Response, out: WritableStream): Promise<void> {
  try {
    let part = first;
    for (let i = 0; ; i++) {
      await part.body!.pipeTo(out, { preventClose: true });
      if (i + 1 === parts.length) break;
      part = await assets.fetch(ASSET_ORIGIN + parts[i + 1]);
      if (!part.ok || !part.body) throw new Error(`missing asset part ${parts[i + 1]}`);
    }
    await out.close();
  } catch (err) {
    console.error("static: serving a pre-compressed file failed", err);
    await out.abort(err).catch(() => {});
  }
}

/** Weak comparison, as If-None-Match requires. */
export function etagMatches(header: string | null, etag: string): boolean {
  if (!header) return false;
  const opaque = (tag: string) => tag.trim().replace(/^W\//, "");
  return header.split(",").some((tag) => tag.trim() === "*" || opaque(tag) === opaque(etag));
}

/** True when Accept-Encoding allows `encoding`, explicitly or through "*". */
export function acceptsEncoding(request: Request, encoding: string): boolean {
  let viaWildcard = false;
  for (const entry of (request.headers.get("Accept-Encoding") ?? "").split(",")) {
    const [name, ...params] = entry.split(";").map((part) => part.trim().toLowerCase());
    const q = params.find((p) => p.startsWith("q="));
    const accepted = q === undefined || Number(q.slice(2)) > 0;
    if (name === encoding) return accepted;
    if (name === "*") viaWildcard = accepted;
  }
  return viaWildcard;
}
