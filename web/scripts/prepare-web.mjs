#!/usr/bin/env node
// Turns the Godot web export (build/web) into the Workers Static Assets directory (web/dist-web).
// Adapted from the Outrun Chase web hosting (same layout and limits).
//
//   node scripts/prepare-web.mjs [--src DIR] [--out DIR] [--quality 0-11] [--cache DIR]
//   node scripts/prepare-web.mjs --placeholder-if-missing  # dev: no export yet -> placeholder page
//   node scripts/prepare-web.mjs --ensure                  # only make sure dist-web exists
//   node scripts/prepare-web.mjs --verify                  # before a deploy: check dist-web
//
// What it does:
// - Moves the engine files (index.js, index.wasm, index.pck, audio worklets) into
//   game/<build id>/, where the id is a hash of their contents, and points index.html there.
//   A page loaded before a deploy can then never combine its files with the new build's (it
//   gets a 404 and the player reloads), and browsers may cache those files forever.
// - Stores .wasm brotli-compressed as <name>.br (Godot's is ~40 MB, over the 25 MiB per-file
//   limit), and .pck too when that saves at least 10%. The Worker serves them under their
//   original names with Content-Encoding: br (src/static.ts).
// - Splits any stored file still over 25 MiB into parts that the Worker concatenates.
// - Sets the viewport meta tag to VIEWPORT_META (viewport-fit=cover for notched phones).
// - Copies CREDITS.md, the Godot licence (web/GODOT_LICENSE.txt) and the licence of the
//   game's font (assets/fonts/MetalMania-OFL.txt, as METAL_MANIA_OFL.txt) next to
//   index.html; the loading screen (web/shell.html) links to all three.
// - Links web/favicon.png (48 px, ~3 KB) as the favicon instead of the full 512 px icon that
//   Godot's export links, and leaves that icon out. The loading screen's logo is web/logo.webp.
//   web/scripts/make-icons.gd makes both from the game icon. After Play, the loading screen
//   shows web/loading.webp, the game's "Loading..." (web/scripts/make-loading.gd).
// - Writes precompressed.json for the Worker and _headers for the files served directly.
// - Fails if any file in dist-web is over 25 MiB or there are more files than the Free plan allows.
// Compressed outputs are cached in node_modules/.cache/prepare-web, keyed by content hash.

import { createHash } from "node:crypto";
import { existsSync } from "node:fs";
import { copyFile, mkdir, readdir, readFile, rm, stat, writeFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs, promisify } from "node:util";
import zlib from "node:zlib";

const WEB_DIR = fileURLToPath(new URL("..", import.meta.url));
const REPO_DIR = path.resolve(WEB_DIR, "..");
let CACHE_DIR = path.join(WEB_DIR, "node_modules", ".cache", "prepare-web");
const MiB = 1024 * 1024;
const MAX_FILE_BYTES = 25 * MiB; // Workers Static Assets: largest file
const PART_BYTES = 24 * MiB; // parts stay safely below that
const MAX_FILES = 20_000; // Workers Free plan: files per Worker version
const MANIFEST = "precompressed.json";
const GAME_DIR = "game";
const IMMUTABLE = "public, max-age=31536000, immutable";
const ALWAYS_COMPRESS = new Set([".wasm"]);
const COMPRESS_IF_WORTH_IT = new Set([".pck"]);
const MIN_SAVING = 0.1;
const TYPES = {
  ".wasm": "application/wasm",
  ".pck": "application/octet-stream",
  ".js": "text/javascript; charset=utf-8",
};
// Replaces the viewport tag of the HTML shell: the loading screen uses CSS
// env(safe-area-inset-*), which needs viewport-fit=cover on notched phones.
const VIEWPORT_META = `<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover, user-scalable=no">`;
const VIEWPORT_TAG = /<meta\s+name=["']?viewport["']?[^>]*>/i;
// Shipped next to index.html: the files that the loading screen links to, and the page's icons.
const FAVICON = "favicon.png";
const EXTRA_FILES = [
  { from: path.join(REPO_DIR, "CREDITS.md"), to: "CREDITS.md" },
  { from: path.join(WEB_DIR, "GODOT_LICENSE.txt"), to: "GODOT_LICENSE.txt" },
  { from: path.join(REPO_DIR, "assets", "fonts", "MetalMania-OFL.txt"), to: "METAL_MANIA_OFL.txt" },
  { from: path.join(WEB_DIR, FAVICON), to: FAVICON },
  { from: path.join(WEB_DIR, "logo.webp"), to: "logo.webp" },
  { from: path.join(WEB_DIR, "loading.webp"), to: "loading.webp" },
];
// Applies to files served directly from Workers Static Assets (not to src/static.ts).
// Everything else keeps the default "Cache-Control: public, max-age=0, must-revalidate" + ETag.
const HEADERS_FILE = `/*
  X-Content-Type-Options: nosniff
/${GAME_DIR}/*
  Cache-Control: ${IMMUTABLE}
/CREDITS.md
  Content-Type: text/plain; charset=utf-8
`;
// Godot's HTML shell: "const GODOT_CONFIG = $GODOT_CONFIG;" and <script src="$GODOT_URL">.
const CONFIG_LINE = /^const GODOT_CONFIG = (.*);$/m;

const brotliCompress = promisify(zlib.brotliCompress);
const brotliDecompress = promisify(zlib.brotliDecompress);

class UsageError extends Error {}

async function main() {
  const { values } = parseArgs({
    options: {
      src: { type: "string", default: path.join(REPO_DIR, "build", "web") },
      out: { type: "string", default: path.join(WEB_DIR, "dist-web") },
      quality: { type: "string", default: "11" },
      cache: { type: "string", default: CACHE_DIR },
      "placeholder-if-missing": { type: "boolean", default: false },
      ensure: { type: "boolean", default: false },
      verify: { type: "boolean", default: false },
    },
  });
  const src = path.resolve(values.src);
  const out = path.resolve(values.out);
  CACHE_DIR = path.resolve(values.cache);
  const quality = Number(values.quality);
  if (!Number.isInteger(quality) || quality < 0 || quality > 11) throw new UsageError("--quality must be 0..11");

  if (values.verify) {
    await verify(out);
    console.log(`prepare-web: ${out} is ready to deploy.`);
    return;
  }
  const prepared = existsSync(path.join(out, MANIFEST));
  if (values.ensure) {
    if (!prepared) await writePlaceholder(out);
    return;
  }
  if (!existsSync(path.join(src, "index.html"))) {
    if (!values["placeholder-if-missing"]) {
      throw new UsageError(`No web export in ${src}. Export the "Web" preset first (WEB.md).`);
    }
    if (!prepared) await writePlaceholder(out);
    console.warn(`prepare-web: no web export in ${src}; ${prepared ? "keeping" : "wrote a placeholder in"} ${out}.`);
    return;
  }
  await prepare(src, out, quality);
  await verify(out);
}

async function prepare(src, out, quality) {
  const html = await readFile(path.join(src, "index.html"), "utf8");
  const config = parseConfig(html, src);
  const exe = config.executable;
  // <exe>.icon.png is Godot's favicon, the full-size icon; the page links FAVICON instead.
  const files = (await listFiles(src)).filter((rel) => rel !== "index.html" && rel !== `${exe}.icon.png`);
  const hashes = new Map();
  for (const rel of files) hashes.set(rel, sha256(await readFile(path.join(src, rel))));
  // Engine files sit at the top level and are named after the executable.
  const engineFiles = files.filter((rel) => !rel.includes("/") && rel.startsWith(`${exe}.`) && /\.(js|wasm|pck)$/.test(rel));
  for (const ext of [".js", ".wasm", ".pck"]) {
    if (!engineFiles.includes(exe + ext)) throw new UsageError(`${src} has no ${exe}${ext}; is the export complete?`);
  }
  const buildId = sha256(engineFiles.map((rel) => `${rel} ${hashes.get(rel)}\n`).join("")).slice(0, 12);
  const prefix = `${GAME_DIR}/${buildId}/`;
  const urlOf = (rel) => (engineFiles.includes(rel) ? prefix + rel : rel);

  await resetDir(out);
  const manifest = { version: 1, placeholder: false, build: buildId, files: {} };
  const usedCache = new Set();
  const rows = [];
  for (const rel of files) {
    const data = await readFile(path.join(src, rel));
    const ext = path.extname(rel).toLowerCase();
    const target = urlOf(rel);
    let stored = data;
    let encoding = "identity";
    if (ALWAYS_COMPRESS.has(ext) || COMPRESS_IF_WORTH_IT.has(ext)) {
      const compressed = await compress(rel, data, hashes.get(rel), quality, COMPRESS_IF_WORTH_IT.has(ext), usedCache);
      if (compressed) {
        stored = compressed;
        encoding = "br";
      }
    }
    if (encoding === "identity" && stored.length <= MAX_FILE_BYTES) {
      await writeOut(out, target, stored);
      rows.push([target, data.length, stored.length, "static"]);
      continue;
    }
    const base = encoding === "br" ? `${target}.br` : target;
    const count = Math.ceil(stored.length / PART_BYTES);
    const parts = count === 1 ? [base] : Array.from({ length: count }, (_, i) => `${base}.${i}`);
    for (const [i, part] of parts.entries()) {
      await writeOut(out, part, stored.subarray(i * PART_BYTES, (i + 1) * PART_BYTES));
    }
    manifest.files[`/${target}`] = {
      type: TYPES[ext] ?? "application/octet-stream",
      encoding,
      size: stored.length,
      etag: `"${sha256(stored).slice(0, 32)}"`,
      cacheControl: target.startsWith(prefix) ? IMMUTABLE : "no-cache",
      parts: parts.map((part) => `/${part}`),
    };
    rows.push([target, data.length, stored.length, `Worker, ${encoding}${count > 1 ? `, ${count} parts` : ""}`]);
  }
  await writeFile(path.join(out, "index.html"), rewriteShell(html, config, urlOf));
  rows.push(["index.html", Buffer.byteLength(html), null, "static, rewritten"]);
  for (const extra of EXTRA_FILES) {
    if (!existsSync(extra.from)) throw new UsageError(`Missing ${extra.from}; it must ship with the web build.`);
    await copyFile(extra.from, path.join(out, extra.to));
  }
  await writeFile(path.join(out, "_headers"), HEADERS_FILE);
  await writeFile(path.join(out, MANIFEST), `${JSON.stringify(manifest, null, 2)}\n`);
  await pruneCache(usedCache);

  console.log(`prepare-web: ${src} -> ${out} (build ${buildId})`);
  const width = Math.max(...rows.map(([rel]) => rel.length));
  console.log(`  ${"file".padEnd(width)} ${"raw bytes".padStart(12)} ${"stored".padStart(12)}  served by`);
  for (const [rel, raw, stored, how] of rows) {
    console.log(`  ${rel.padEnd(width)} ${bytes(raw).padStart(12)} ${(stored === null ? "" : bytes(stored)).padStart(12)}  ${how}`);
  }
}

function parseConfig(html, src) {
  const match = CONFIG_LINE.exec(html);
  if (!match) throw new UsageError(`${src}/index.html has no "const GODOT_CONFIG = {...};" line (custom HTML shell?)`);
  const config = JSON.parse(match[1]);
  if (typeof config.executable !== "string" || config.executable === "") {
    throw new UsageError(`${src}/index.html: unexpected GODOT_CONFIG.executable ${JSON.stringify(config.executable)}`);
  }
  return config;
}

/**
 * Points the engine loader (GODOT_CONFIG) and the <script> tag at the build directory, replaces
 * the viewport meta tag of the shell with VIEWPORT_META, and links FAVICON as the favicon.
 */
function rewriteShell(html, config, urlOf) {
  const exe = config.executable;
  // Godot's head include: <link id="-gd-engine-icon" rel="icon" type="image/png" href="<exe>.icon.png" />
  const iconHref = `href="${exe}.icon.png"`;
  const iconLinks = html.split(iconHref).length - 1;
  if (iconLinks !== 1) throw new UsageError(`index.html should link ${exe}.icon.png once (the favicon), found ${iconLinks}`);
  const rewritten = { ...config, executable: urlOf(`${exe}.wasm`).slice(0, -".wasm".length) };
  if (typeof config.mainPack === "string") rewritten.mainPack = urlOf(config.mainPack);
  // The loader looks sizes up by the exact path it fetches; they drive the progress bar.
  rewritten.fileSizes = Object.fromEntries(Object.entries(config.fileSizes ?? {}).map(([rel, size]) => [urlOf(rel), size]));
  const script = `<script src="${exe}.js"></script>`;
  if (!html.includes(script)) throw new UsageError(`index.html does not contain ${script}`);
  const viewports = html.match(new RegExp(VIEWPORT_TAG.source, "gi")) ?? [];
  if (viewports.length !== 1) {
    throw new UsageError(`index.html should have exactly one <meta name="viewport"> tag, found ${viewports.length}`);
  }
  return html
    .replace(CONFIG_LINE, () => `const GODOT_CONFIG = ${JSON.stringify(rewritten)};`)
    .replace(script, () => `<script src="${urlOf(`${exe}.js`)}"></script>`)
    .replace(VIEWPORT_TAG, () => VIEWPORT_META)
    .replace(iconHref, () => `href="${FAVICON}"`);
}

/** Brotli at `quality`, cached by content. Returns null when `onlyIfWorthIt` and it saves < 10%. */
async function compress(rel, data, hash, quality, onlyIfWorthIt, usedCache) {
  const key = `${hash}-q${quality}`;
  const cached = path.join(CACHE_DIR, `${key}.br`);
  const skipped = path.join(CACHE_DIR, `${key}.skip`);
  if (existsSync(skipped)) {
    usedCache.add(path.basename(skipped));
    return null;
  }
  let compressed = existsSync(cached) ? await readFile(cached) : null;
  if (!compressed) {
    await mkdir(CACHE_DIR, { recursive: true });
    if (onlyIfWorthIt) {
      // A quick pass decides whether the slow one is worth it (a .pck is mostly compressed media).
      const probe = await brotli(data, Math.min(quality, 5));
      if (probe.length > data.length * (1 - MIN_SAVING)) {
        await writeFile(skipped, `${probe.length}/${data.length} bytes at q5\n`);
        usedCache.add(path.basename(skipped));
        console.log(`prepare-web: ${rel} does not compress well (${percent(probe.length, data.length)} at q5); stored as is`);
        return null;
      }
    }
    const started = Date.now();
    process.stdout.write(`prepare-web: compressing ${rel} (${bytes(data.length)} bytes, brotli q${quality})... `);
    compressed = await brotli(data, quality);
    console.log(`${bytes(compressed.length)} (${percent(compressed.length, data.length)}) in ${((Date.now() - started) / 1000).toFixed(1)} s`);
    await writeFile(cached, compressed);
  }
  // Round trip, so a corrupt cache entry can never be deployed.
  if (sha256(await brotliDecompress(compressed)) !== hash) {
    await rm(cached, { force: true });
    throw new Error(`brotli round trip failed for ${rel}; run again`);
  }
  usedCache.add(path.basename(cached));
  if (onlyIfWorthIt && compressed.length > data.length * (1 - MIN_SAVING)) return null;
  return compressed;
}

function brotli(data, quality) {
  return brotliCompress(data, {
    params: {
      [zlib.constants.BROTLI_PARAM_QUALITY]: quality,
      [zlib.constants.BROTLI_PARAM_LGWIN]: 24, // 16 MiB window, the largest that decoders accept
      [zlib.constants.BROTLI_PARAM_SIZE_HINT]: data.length,
    },
  });
}

/** Checks dist-web against the Workers Static Assets limits; throws when it would not deploy or not load. */
async function verify(out) {
  const manifestPath = path.join(out, MANIFEST);
  if (!existsSync(manifestPath)) throw new UsageError(`${out} is not prepared; run npm run prepare-web.`);
  const manifest = JSON.parse(await readFile(manifestPath, "utf8"));
  if (manifest.placeholder) {
    throw new UsageError(`${out} holds the placeholder page. Export the web build, then run npm run prepare-web.`);
  }
  const files = await listFiles(out, { all: true });
  if (files.length > MAX_FILES) throw new UsageError(`${files.length} files; Workers Free allows ${MAX_FILES}.`);
  const tooBig = [];
  for (const rel of files) {
    const { size } = await stat(path.join(out, rel));
    if (size > MAX_FILE_BYTES) tooBig.push(`${rel} (${bytes(size)} bytes)`);
  }
  if (tooBig.length > 0) {
    throw new UsageError(`Over the 25 MiB per-file limit of Workers Static Assets: ${tooBig.join(", ")}`);
  }
  for (const [urlPath, file] of Object.entries(manifest.files)) {
    for (const part of file.parts) {
      if (!existsSync(path.join(out, part))) throw new UsageError(`${urlPath}: missing part ${part}`);
    }
  }
  for (const required of ["index.html", ...EXTRA_FILES.map((f) => f.to)]) {
    if (!existsSync(path.join(out, required))) throw new UsageError(`${out} has no ${required}`);
  }
  const html = await readFile(path.join(out, "index.html"), "utf8");
  if (!html.includes(VIEWPORT_META)) throw new UsageError(`${out}/index.html lacks ${VIEWPORT_META}; run npm run prepare-web.`);
  if (!html.includes(`href="${FAVICON}"`)) throw new UsageError(`${out}/index.html does not link ${FAVICON}; run npm run prepare-web.`);
  // Everything the loader fetches must exist, as a file or through the manifest.
  const config = parseConfig(html, out);
  for (const rel of [`${config.executable}.js`, `${config.executable}.wasm`, config.mainPack ?? `${config.executable}.pck`]) {
    if (!existsSync(path.join(out, rel)) && !manifest.files[`/${rel}`]) {
      throw new UsageError(`index.html loads ${rel}, which is missing`);
    }
  }
}

async function writePlaceholder(out) {
  await resetDir(out);
  await writeFile(
    path.join(out, "index.html"),
    `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
${VIEWPORT_META}
<title>Molotov Madness</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#05060f;color:#c8c8d8;font:16px/1.5 system-ui,sans-serif}main{max-width:34rem;padding:2rem}code{color:#fff}</style>
</head>
<body>
<main>
<h1>Molotov Madness</h1>
<p>No web build has been prepared yet.</p>
<p>Export the <code>Web</code> preset to <code>build/web</code>, then run <code>npm run prepare-web</code> in <code>web/</code> (WEB.md).</p>
</main>
</body>
</html>
`,
  );
  for (const extra of EXTRA_FILES) {
    if (existsSync(extra.from)) await copyFile(extra.from, path.join(out, extra.to));
  }
  await writeFile(path.join(out, "_headers"), HEADERS_FILE);
  await writeFile(path.join(out, MANIFEST), `${JSON.stringify({ version: 1, placeholder: true, files: {} }, null, 2)}\n`);
}

/** Deletes and recreates `dir`, refusing anything that does not look like an output of this script. */
async function resetDir(dir) {
  if (existsSync(dir)) {
    const entries = await readdir(dir);
    if (entries.length > 0 && !entries.includes(MANIFEST)) {
      throw new UsageError(`Refusing to empty ${dir}: it was not created by prepare-web (no ${MANIFEST}).`);
    }
    await rm(dir, { recursive: true, force: true });
  }
  await mkdir(dir, { recursive: true });
}

/** Relative POSIX paths of the files under `dir`, sorted. Skips dotfiles unless `all`. */
async function listFiles(dir, { all = false } = {}) {
  const entries = await readdir(dir, { recursive: true, withFileTypes: true });
  return entries
    .filter((e) => e.isFile())
    .map((e) => path.relative(dir, path.join(e.parentPath, e.name)).split(path.sep).join("/"))
    .filter((rel) => all || !rel.split("/").some((segment) => segment.startsWith(".")))
    .sort();
}

async function writeOut(out, rel, data) {
  const file = path.join(out, rel);
  await mkdir(path.dirname(file), { recursive: true });
  await writeFile(file, data);
}

async function pruneCache(used) {
  if (!existsSync(CACHE_DIR)) return;
  for (const name of await readdir(CACHE_DIR)) {
    if (!used.has(name)) await rm(path.join(CACHE_DIR, name), { force: true });
  }
}

function sha256(data) {
  return createHash("sha256").update(data).digest("hex");
}

function bytes(n) {
  return n.toLocaleString("en-US");
}

function percent(part, whole) {
  return `${((100 * part) / whole).toFixed(1)}%`;
}

main().catch((err) => {
  console.error(`prepare-web: ${err instanceof UsageError ? err.message : err.stack}`);
  process.exitCode = 1;
});
