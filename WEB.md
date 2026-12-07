# Molotov Madness on the web

The web build runs at https://molotovmadness.angadkambli.com. It is exported with Godot 4.7.2
and hosted on Cloudflare Workers Static Assets (Free plan).

## Build and deploy

1. Install the Godot 4.7.2 export templates, then export the Web preset:

   ```
   godot --headless --path . --export-release "Web" build/web/index.html
   ```

2. Prepare the files for hosting and deploy (Node 22.18 or later; `npx wrangler login` once):

   ```
   cd web
   npm install
   npm run prepare-web
   npm run deploy
   ```

   `prepare-web` (web/scripts/prepare-web.mjs) moves the engine files into
   `game/<build id>/`, stores index.wasm and index.pck brotli-compressed (the Worker in
   web/src/static.ts serves them with `Content-Encoding: br`), and checks the Free plan's
   limits, such as 25 MiB a file. `npm run deploy` runs that check again before uploading.

## What changed for the web

Desktop and Android builds keep their Forward+ look, apart from the desktop floor light. The
input changes apply everywhere.

- **Renderer (web).** Compatibility (WebGL 2) instead of Forward+
  (`renderer/rendering_method.web`). It has no SDFGI, SSIL, SSR or volumetric fog, so on that
  renderer only (`State.is_compat`) the camera keeps the light that shines down from it, dim
  and navy, which lights the floors (testing/camera.gd; without it they stayed black until a
  molotov burned), the levels' WorldEnvironment adds a dim ambient light and stronger glow
  (levels/world_environment.gd), the menu fades with depth fog instead of volumetric fog
  and uses less bloom, which blurred its title (MainMenu.gd), and the rotating lights get a
  larger shadow bias.
- **Neon glow on the floors (web).** In place of the light that global illumination bounces
  from the walls' neon onto the floor on desktop, each wall lays a soft blue glow on the
  floor along its sides (levels/wall.gd, levels/wall_glow.gdshader).
- **Floor light (desktop).** Since Godot 4.4, SDFGI turns the sky by the environment's sky
  rotation, which puts a dark part of the nebula above the levels, so on Forward+ the floors
  went near black until a molotov burned. On Forward+ only, the levels' WorldEnvironment adds
  a navy light shining straight down, like the camera's light on Android, which brings back
  the jam build's floor colour (levels/world_environment.gd).
- **Input (all platforms).** Touch screens get twin sticks: the left one moves, the right one
  aims, and letting go throws. Other devices use keyboard and mouse, or a gamepad whose right
  stick aims and throws the same way. `State.input_mode` tracks the device used last. The
  menu's buttons and hints follow it, and so do the titles of levels 1 and 2
  (UI/level_title.gd), even mid-level: "WASD? Click!" and "Clickhold" for keyboard and
  mouse, "Left thumb? Right thumb!" and "Thumbhold" for touch, "Left stick? Right stick!" and
  "Stickhold" for gamepads.
- **Interface (all platforms).** The menus, HUD and result screens are built in code from
  shared pieces in UI/ (ui_kit.gd, game_button.gd, menu_nav.gd). The 2D layer is 648 units
  tall on every platform now (stretch mode `canvas_items`, aspect `expand`, formerly set for
  the web only). Buttons react to a finger themselves (`_gui_input`), since
  `emulate_mouse_from_touch` stays off; the virtual sticks stop reading touches while a
  panel, the level 1 card or a result screen is up. Progress, the sound setting and the
  level 1 card are saved in `user://progress.cfg`, which the web build keeps in the
  browser's IndexedDB; a private window that keeps no files plays on without saving.
  Scene changes fade through a dark "Loading..." layer (UI/fade_layer.gd) instead of white.
- **Result words (web).** On the Compatibility renderer the win and lose screens turn the
  levels' glow down (intensity 1.0, bloom 0.05) while their words show, since the levels'
  strong glow smeared bright text (testing/camera.gd).
- **Download (web).** The export plugin in addons/web_export swaps the 4K floor and wall
  textures and the MP3 music for the lean copies in assets/web/. The export uses VRAM
  compression for desktop and mobile, and the single-threaded template needs no cross-origin
  isolation. Sound effects are now imported as QOA on every platform.
- **Page (web).** web/shell.html shows loading progress, starts the engine from the Play
  button (so that click unlocks audio; 50 ms after it, see "Shader compile stalls"), and
  has a full-screen button, a hint to turn phones sideways and the credits. Its logo is
  web/logo.webp (256 px, 9 KB), and the tab icon is
  web/favicon.png (48 px, 3 KB): prepare-web ships them instead of the 167 KB icon that
  Godot's export links. web/scripts/make-icons.gd remakes both from assets/icon.png with
  Godot. The game starts windowed and fills the browser window. The page itself loads no
  analytics. Cloudflare adds its Web Analytics beacon at the edge, as on
  every angadkambli.com site. Its credits are 14 px, each credit link takes a touch 44 px
  tall, and on touch screens the full-screen button is 48 px.
- **Page messages (web).** The game listens to the page through `window.molotovPage`
  (web/shell.html, `State._connect_page()`): the page sends the safe-area insets of
  notched phones (read from `env(safe-area-inset-*)` on a hidden element) on start, resize
  and rotation, so the HUD and buttons keep clear of the notch and the home bar; and it
  asks the game to pause when the page leaves full screen (the browser takes Esc for that,
  so the game never sees the key), when the tab is hidden, when the window loses focus
  (Godot's web build only lets go of held keys then, and tells the game nothing), and when
  the turn-your-phone notice comes up.
- **Export (web).** The Web preset exports the files it lists and what they depend on
  (export filter "resources", formerly "scenes"). Godot does not follow `preload()` in
  scripts, so the list also names the UI scripts, levels/level_warm_up.gd, the virtual stick
  scene and its disc texture, which only other scripts load. Add new ones there, or the web
  build stops with "Preload file ... does not exist".
- **Resolution (phones and tablets, web).** web/shell.html caps `devicePixelRatio`, by
  which Godot sizes its canvas, at 1.5 on touch screens, whose screens have up to 3 pixels
  per CSS pixel. A phone then fills a quarter of the pixels, and the game and its HUD look
  slightly softer. In phone emulation (844 × 390 at 3×), uncapped frame rates rose by about
  40 % in levels 1 and 7, 50 % in level 4, 60 % while a molotov burns, and doubled in the
  menu. Godot's own 3D resolution scaling would have kept the HUD sharp, but on the
  Compatibility renderer it cut the frame rate about sevenfold in Chrome on Windows, at any
  scale below 1.

## Shader compile stalls

The Compatibility renderer compiles shaders the first time it draws with them, and the web
has no shader cache. On Windows, browsers translate WebGL to Direct3D 11, whose compiler is
slow on Godot's large shaders. In Chrome on a laptop with Radeon 780M graphics, level 1
froze for about 25 s and the first throw for about 8 s. These changes move nearly all of
that compiling to where the screen says "Loading...": while the game opens, and as the first
level of a visit starts. Throws no longer freeze the picture (measurements with the new
interface follow the list):

- web/shell.html patches shader sources before they compile. It replaces the default variants
  that Godot compiles for every new material but this game never draws with (all of its draws
  define `DISABLE_LIGHTMAP`), and the 2D variants of the particle shaders, with tiny stand-ins.
  It also drops the particle shaders' loops over attractors and colliders, which the game
  does not use.
- `_warm_up_throw()` in player/player.gd burns an invisible molotov under the floor during
  the level's first five frames, so the throw's shaders compile with the level's.
- The first time a level starts in a visit, levels/level_warm_up.gd draws its throws under
  the level's "Loading..." ink, which UI/HUD.gd keeps up for 8 frames instead of 6: a
  molotov in flight where a throw leaves the hand, one burning on the floor, a creature
  burning beside it and the red flash of a hit, and the bottle's shadowed lights beside each
  kind of thing in the level (the player, the creatures, walls, their tops, floors). The
  renderer draws an object's first shadowed light, omni lights first, in a variant of its
  own, and a throw often lights a wall with the spot light alone, so the lights come in two
  sets: two omni lights and the spot light, then (once `_warm_up_throw()` is over) the spot
  light alone. Meanwhile the camera sees the whole level, and the last frame draws it with
  the level's own lights alone. All of it is inert: no scripts, sounds, collisions or
  counts. The player and the creatures wait, and oxygen drains only once the level plays.
  A level already warmed in this visit skips it, so "Try again" is as quick as before.
- singletons/shader_warm_up.gd, an autoload, draws level 1 offscreen before the menu shows,
  with the game paused: without the level's scripts and sounds, five frames with such a
  molotov burning in it, then five without. The level and the molotov stay loaded, with
  their compiled shaders. As the levels share most of their shaders, the first level played
  in a visit, whichever it is, then waits 2.3 to 2.5 s less under its "Loading..." (its
  throws still warm up as above), and the wait before the menu is 2.3 to 2.4 s longer.
  Measured without level 1 in this warm-up (only the result words), the throws stayed as
  smooth: the time only moves from the menu's wait to the first level's.
- In the same way as the throw, the camera draws every layer of the three result screens'
  words for two frames, tiny and in front of it, when a level starts (`warm_up()` in
  UI/transition.gd). The level shows only after six frames on the web (UI/HUD.gd), with
  "Loading..." on screen until then. The words' meshes, noise and materials are made once
  and shared by every level, and shader_warm_up.gd draws them too, so their shaders compile
  while the game opens. Made again for each level (meshing the text, making the fire's
  noise, compiling materials that had been freed with the last level), they had made the
  first frame of every level 1.1 to 2.2 s long.
- While the game opens, the screen stays dark until the warm-up is over (its `finished`
  signal). From the game's first frame, the ink covers the menu's white opening, with
  "Loading..." in cream as between levels (`cover_launch()` in UI/fade_layer.gd). Then the
  ink lifts over 0.25 s, and the jam's white reveal into the menu plays as before. Before
  that first frame, the loading page shows the same: after Play it turns the ink's navy,
  with the game's "Loading..." in the same place and size. That word is web/loading.webp
  (8 KB), which web/scripts/make-loading.gd draws with Godot's text server in the game's
  font; a raw export has no such file, and there the page writes the word in cream. The
  engine starts 50 ms after the click, so that the browser draws that first: from the
  start until the game's first frame (4.2 to 4.5 s on that laptop) it cannot draw the page
  again. The start still counts as part of the click, so the menu music plays at once:
  checked in Chrome with its usual autoplay policy (a scripted click, without the player's,
  leaves the sound off). Chrome and Firefox let a page play sound once it has had a click,
  and Safari passes a click on to timers of up to a second set in it. On the web, Godot's
  boot splash and default clear colour are the ink's navy too (project.godot), though
  neither shows: the loading page stays up until the game's first frame.

Measured in headless Chrome on that laptop, in a new browser profile each time, at
1280 × 720 and in phone emulation at 844 × 390: the opening warm-up's long frames add up to
3.4 to 5.6 s (the longest 2.1 to 4.7 s). The first level started in a visit then stays
under "Loading..." for 2.8 to 3.6 s (level 4: 4.2 to 4.4 s), 1.9 to 2.7 s longer than
without levels/level_warm_up.gd (level 4: 1.3 to 1.7 s). Played on from there, each new
level takes 0.19 to 0.35 s (level 4: 1.0 to 1.2 s, down from 2.0 to 2.7 s, as the first
level compiled most of its shaders), and "Try again" 0.16 to 0.21 s, as before. At the
release and the landing of each level's first two throws, no frame took 100 ms or more (the
longest 63 ms), playing levels 1 to 8 in order or starting each from Levels. Levels 1 and
2 have one creature, which the first hit ends, so there the first throw also missed once.
Before, those throws froze the picture for up to 0.40 s on levels 3 to 8, 0.26 s on level
1 and 0.38 s on level 2. Closing level 1's card no longer stalls (0.13 to 0.14 s before),
the interface's own 2D programs link in under 1 ms, and the words show with a frame of 78
to 94 ms.

**Re-check them after upgrading Godot**, or after adding lightmaps, 2D particles, or particle
attractors or colliders: the patch matches Godot 4.7.2's shader sources.

## Sizes

| File | Exported | Stored on Cloudflare | Downloaded on a first visit |
| --- | ---: | ---: | ---: |
| index.wasm | 39.5 MB | 6.9 MB (brotli) | 6.9 MB |
| index.pck | 19.8 MB | 7.7 MB (brotli) | 7.7 MB |
| index.js | 280 KB | 280 KB | 74 KB (compressed by Cloudflare) |
| Page, icons, audio worklets, credits | 244 KB | 105 KB | 29 KB |
| Cloudflare Web Analytics beacon | | | 11 KB |
| **Total** | 59.9 MB | 15.0 MB | **14.7 MB** |

The page downloads as 8 KB (Cloudflare compresses it), the logo as 9.7 KB, the favicon as
3.2 KB and the "Loading..." word as 8.5 KB, each once. Engine files are cached for a year
under their build id, so a repeat visit only checks the page and icons for changes.

## Testing

Tested in headless Chrome on Windows, in a desktop window (1280 × 720 and 1920 × 1080), in
phone emulation (touch; 844 × 390 at 3× and 667 × 375 at 2×, with and without a notch) and
with a simulated standard gamepad: loading, the menu for new and returning players, level 1's
card, moving, throwing and the aim, the pause menu and every way into it (Esc, P, Start, the
pause button, the window losing focus, a hidden tab, leaving full screen, a phone turned
upright, a gamepad disconnecting), the win, lose and ending screens and their inputs, the
level picker, saved progress and sound after a reload, audio, each device's level hints, and
the hint to turn phones sideways. A temporary debug autoload, never committed, reached the
results and the ending quickly. Desktop's Forward+ look was checked in a Godot window. Not
yet tested on real phones (Safari on iPhone included), in Firefox or Safari, with a real
gamepad, or on touch laptops.
