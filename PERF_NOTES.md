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

