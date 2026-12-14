# Performance pass, 13 Dec 2026

Backups of every changed original are in /workspace/duskrealm-backup-perf (scripts, scenes, missions, art_pipeline, original audio and .import files, presets).
A pristine copy of the old project minus art folders is in /workspace/duskrealm-baseline for before and after comparisons.
Previous zips are exports/shadow-of-the-fen-web-itch-previous.zip and exports/shadow-of-the-fen-web-itch-nothreads-previous.zip. The old threaded export folder is exports/web-previous-threaded.

Benchmark switches (run under xvfb with --rendering-driver opengl3), after the -- separator
--bench=FRAMES [--crowd=N] [--census] [--hudcensus] [--governor] [--nohud] [--noglow] [--nofogenv] [--nolights] [--nounits] [--noshadowtext]


# Low spec pass, 13 Dec 2026 (target, 2012 MacBook Pro, Intel HD 4000, Brave on Catalina)

Backups made before this pass, /workspace/duskrealm-backup-lowspec-*/ (project.tgz of the whole project without the export folders, plus the zip that was current).
exports/shadow-of-the-fen-web-itch-previous.zip is the 16.3 MB build from earlier today, exports/shadow-of-the-fen-web-itch-prev2.zip is the older 24.5 MB build.

## Root causes found
1. The night sky shader animates (twinkling stars uses TIME) and the environment used the sky for reflections, so Godot rebuilt the sky reflection map every single frame. Biggest single cost (native llvmpipe bench 85 ms down to about 41 ms per frame once this and glow were off).
2. Screen wide glow bloom ran every frame on every machine (PerfGovernor only removed it after 3+ seconds of slow frames).
3. The whole pine forest was one MultiMesh per variant across the entire map, plus one MultiMesh for the horizon ring, so every pine on the map was drawn every frame even off screen (95k of the 138k triangles).
4. HUD text drop shadows broke 2D batching and doubled the draw calls (741 down to 397 draw calls just from the shadows).
5. Up to 27 lantern lights, each adding extra drawing passes in the Compatibility renderer.
6. The renderer itself was already right (gl_compatibility, WebGL2), no MSAA, no SSAO, no shadows, no volumetric fog. thread_support stays false.

## Changes
- New autoload Graphics (scripts/core/GraphicsSettings.gd). Low, Medium and High levels, saved in user://graphics.cfg. The web build defaults to Low, desktop to High.
  Tier table, 4 High (original look), 3 Medium (no glow, no sky reflections, 16 lights), 2 Low (3D at 75% resolution, 8 lights), 1 and 0 emergency steps (60% and 50%, 4 and 2 lights).
- Graphics button on the title screen and in the pause menu (cycles Low, Medium, High).
- PerfGovernor rewritten. Hands the light budget to the lanterns nearest the camera every 0.5 s (lights outside the budget get light_cull_mask 0 so they light nothing and cost no passes), steps down a tier when frames average slower than about 30 fps, steps back up after 8 s above about 45 fps, never above the chosen level. Never counts paused time.
- Sky reflections off and sky radiance 32 below High. Glow only on High.
- Pinewood split into 12 x 12 tile chunks per variant, horizon pines into 32 unit blocks, so off screen chunks are culled. Identical look and identical RNG order (gameplay and tree felling unchanged).
- HUD label shadows off on Low (HUD.text_shadows_on / apply_text_shadows), restored on Medium and High.
- Web page, a spinning ring under the Godot download bar and a page level "Lighting the lanterns..." cover with a CSS spinner while a mission builds and shaders compile (Main.set_web_loading). It keeps turning even while the game thread is busy.
- If WebGL2 is missing, the error box now adds a Brave or Chrome on Mac tip (graphics acceleration, Shields).
- ensure_cross_origin_isolation_headers turned off (not needed without threads).
- Test hooks, WebProbe autoload (add ?probe to the page address to print fps, tier and draw calls every 2 s), --gfx=low|medium|high, --tier=N, --nogov, --hide=Name, --listprops, and bench now prints CPU render time.

## Numbers (box, honest proxies, not real HD 4000 hardware)
Native Godot under xvfb with llvmpipe, 1280 x 720, mission 1 bench (--bench --crowd=0 --nogov)
- before (original look) 85 ms per frame, 741 draw calls, 138k triangles
- after on Low (tier 2) 26 ms per frame, 295 draw calls, 69k triangles. High look is pixel identical to before apart from twinkle timing.

Browser test, Chrome 157 with WebGL2 on llvmpipe (ANGLE GL), 1280 x 720, CPU throttled 4x through DevTools, test scripts in /workspace/shadow-lowspec (test.js, gfxtest.js, errtest.js)
- engine start to title about 9 s locally both before and after (no network), title 60 fps both
- Start Campaign to briefing ready about 3 s after
- mission 1 play, before about 9.4 fps (p95 frame 120 ms), after about 26 fps (p95 50 ms) once the governor settles
- Chrome total memory about 1.9 GB in both (most of it is the software GPU), JS heap 10 to 12 MB
Browser test with SwiftShader (very pessimistic, the 2D title alone only reaches 28 fps), mission play 2.7 fps before, about 7 fps after.

## Tests
autotest (victory t=336, same as before), check-all 12 of 12, passwordtest pass, audiotest, playtest (victory t=273), uitest 44 of 44.


# Selection lag, tutorial and sword loader pass, 14 Dec 2026 (v1.1)

Backup made before this pass, /workspace/duskrealm-backup-selectfix-20261214/ (project.tgz without exports or .godot, plus the zip that was current). The previous zip is now exports/shadow-of-the-fen-web-itch-prev-lowspec.zip.

## What was slow with a big selection
1. Every right click with villagers selected tested all 1542 pines on the map one by one (two screen projections each) to see if a tree was under the cursor. About 4 ms native on its own, far more in the browser on an old CPU.
2. A group move worked out every unit's A star path in the same frame. With 30 or more units that was about 20 ms native per click.
3. The screen to ground pick marched a ray in half unit steps from the camera itself, so most of the steps were in empty air.
4. The selection card set a fresh theme override on its crest every quarter second, which relaid out the whole card.
5. The fog of war eased all 4096 tiles every tenth of a second whenever a friendly unit changed tile, which is all the time while a group is walking.
6. The placement ghost (press 1 or 2) rebuilt the whole building mesh every time, and its see through material and the selection rings were only compiled by the GPU the first time they appeared. On Intel HD 4000 under ANGLE that first compile can freeze the page for a moment, which looks like a hang on the first select or build.

## Changes
- RTSController.pick_tree only tests pines within 7 tiles of the clicked ground point.
- Group moves path the first 4 units at once and queue the rest. GameWorld serves the queue with a 1.5 ms budget per frame (at least 3 a frame). Unit.path_pending keeps those units in place until their path arrives.
- CameraRig.ground_point starts the ray march where the ray drops below the highest point of the map (GameWorld.top_height).
- HUD only swaps the crest style when it actually changes.
- FogOfWar keeps an active list of tiles that are still easing and only touches those.
- Placement ghosts are built once per kind and then shown or hidden, and only change material when the colour flips.
- RTSController.prewarm shows both ghosts in both colours, every selection ring and the move marker for the first frames of a mission, under the loading cover, so their shaders compile before the player can click.
- A* jumping (JPS) was tried and rejected, it was 8 times slower on these maps.

## Numbers (native Godot under xvfb with llvmpipe, 1280 x 720, Low, no governor, --bench=180 --selbench)
Mission 1 as Paul plays it (6 units selected)
- right click order, before 0.5 to 10.5 ms (avg about 6), after 0.5 to 1.1 ms
- frame avg with everything selected and walking, before 32.5 ms, after 31.4 ms (render bound on llvmpipe)
With 30 extra units (32 selected)
- right click order, before about 20 ms (up to 25), after 0.6 to 1.7 ms
- moving with selection, worst frame before 78.6 ms, after 55.9 ms, script process before 63 ms, after 50 ms
- fog update while walking, before 1.54 ms, after 0.96 ms
Browser (Chrome on llvmpipe, 4x CPU throttle, seltest.js), Mission 1, select all then 12 right clicks, about 21 fps before and after with no frame over 250 ms in either. The software GPU is the limit in that proxy, so the gains show up as fewer click spikes rather than higher average fps.

## Tutorial
scripts/ui/Tutorial.gd. Eleven tips on Mission 1, shown one at a time under the top bar. Each one moves on when the player does it, info tips have a Next button. Skip tutorial ends it, H or Show Tutorial in the pause menu starts it again, user://tutorial.cfg remembers that it was finished or skipped. Not created for automated runs. --tuttest walks every tip with real commands.

## Sword loader
The page loader is in export_presets.cfg (html/head_include), with a readable copy in web_shell/head_include.html. A sword slides out of its sheath as the download progresses, then keeps drawing while the engine wakes. The same sword plays on the in game "Lighting the lanterns" cover. CSS and inline SVG only, the animation is a compositor transform so it keeps moving while the game thread is busy, and the 100 ms progress poll stops as soon as the game starts.

## Tests after this pass
autotest victory t=337, check-all 12 of 12, passwordtest pass, playtest victory t=266, uitest 44 of 44, tuttest pass.


# v1.1 fix pass, 14 Dec 2026
Backup before this pass, /workspace/duskrealm-backup-prefix-20261214-newgame/. The v1.1 zip that had the problems is exports/shadow-of-the-fen-web-itch-v1.1-broken.zip.
1. Faint duplicate "Lighting the lanterns..." behind the sword. Main.restart_mission drew the in game LoadingLayer panel (HUD label, Main.gd _show_loading) AND the page cover (sword). The cover is 94 percent opaque, so the in game label showed through it, big and faint. On the web only the page cover is shown now.
2. New Game stall. Not reproducible in Chromium (SwiftShader and llvmpipe), so the fix is defensive. The shader prewarm (ghosts and rings) now runs in _hide_web_loading after the cover has been hidden, not before, so a slow GPU can no longer keep the cover up. The page cover also changes its caption after 30 seconds and hides itself on a wasm error so a crash message is never buried.
