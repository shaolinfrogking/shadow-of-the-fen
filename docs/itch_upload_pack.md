# Shadow of the Fen itch.io upload pack

Ready to paste into the itch.io project editor. Prepared 12 Dec 2026.

## Title

Shadow of the Fen

## Short description (the one line tagline)

Hold the Fenmarch with lantern light and steel across twelve missions of dark fantasy real time strategy.

## Full description (paste into the description box)

The marsh bells have fallen silent and the Mirekin Horde is crawling out of the mire.

Shadow of the Fen is an original dark fantasy real time strategy campaign set in a moonlit low poly world. You command the Lantern Wardens, a thin line of villagers and sworn defenders who keep the fen road alive one lantern at a time. Gather gold and timber, raise homesteads and watchhouses, train Wardens and push back the dark across twelve missions.

**What you get**

* Twelve handcrafted missions, from the first defence of Thornwatch to the siege of the Black Mire Citadel
* Mission goals that change as you go, including rescue, escort, survive and reach objectives
* Fog of war, so every lantern you carry forward reveals a little more of the marsh
* A command camera with box select and right click orders, plus an eye level view so you can walk the fen yourself
* A looping ambient and battle soundtrack that rises when blades are drawn and settles when the fighting stops
* Separate Music and Sound Effects volume sliders in the pause menu
* A short rune password for every mission, so you can return to any chapter at any time

**Look and feel**

Midnight blues and royal purples, dark evergreen pines, emerald Moonstone crystals, cyan creek water and warm amber lanterns under a starry sky. The art takes its cues from early 2000s low poly 3D games.

**Controls**

* Left click or drag a box to select
* Right click to move, mine, fell timber, build, return loads or attack
* WASD or arrow keys to pan, mouse wheel to zoom, Q and E to rotate
* 1 and 2 to place a Homestead or Watchhouse with a Villager selected
* T to train from a selected Keep or Watchhouse
* V to switch to the eye level camera
* P to enter a password
* Esc for the pause menu

**Playing in the browser**

Click the game once to give it focus and then press the fullscreen button for the best view. A desktop browser with a mouse and keyboard is required. Chrome, Edge and Firefox all work. The game saves your volume settings between visits.

**Credits**

Original game, code, art and sound effects by the Shadow of the Fen team. Built with Godot Engine under the MIT licence. Full music credits are below and on the in game Credits screen.

## Required music credit line (CC BY 4.0)

Paste this exactly into the description under Credits.

"Darkness March" by Alexandr Zhelanov (https://opengameart.org/content/darkness-march), licensed under Creative Commons Attribution 4.0 (https://creativecommons.org/licenses/by/4.0/). Resampled and trimmed for looping.

Courtesy credits (CC0, optional but kind)

* "Cathedral in the Forest" and "Ancient Caverns" by congusbongus, OpenGameArt.org
* "Medieval Victory Theme" and "Medieval Defeat Theme" by RandomMind, OpenGameArt.org

## Classification and tags

* Kind of project is HTML
* Classification is Games
* Genre is Strategy
* Release status is Released
* Pricing is a free or donate choice (your call, no code change needed)
* Tags (itch.io allows up to 10), Strategy, Real Time Strategy, Dark Fantasy, Low poly (itch lists this tag as low-poly), 3D, Singleplayer, Retro, Fantasy, Atmospheric, Godot
* Platform shown is Web (HTML5), no downloads needed
* AI and content disclosure, answer honestly for the music and art pipeline before publishing

## Uploads

Upload this single file.

/workspace/duskrealm-rts/exports/shadow-of-the-fen-web-itch.zip

It holds index.html directly at the ZIP root with index.js, index.wasm, index.pck, index.audio.worklet.js, index.worker.js and the icons. About 24.5 MB zipped and 51.3 MB unpacked, well under the 500 MB cap.

## Embed options and SharedArrayBuffer

This build uses Godot 4.3 threads (variant/thread_support is on), so the page needs cross origin isolation. On itch.io that is a single toggle and no service worker is needed.

1. Under Uploads, tick **This file will be played in the browser** next to the ZIP.
2. Embed options, choose **Click to launch in fullscreen** or **Embed in page**.
3. Viewport size 1600 by 900 (matches the game window, 1280 by 720 also works).
4. Tick **Fullscreen button**.
5. Leave **Mobile friendly** off and leave **Automatically start on page load** off so audio can start after a click.
6. Frame options, tick **SharedArrayBuffer support**. itch.io then serves the Cross Origin Opener Policy and Cross Origin Embedder Policy headers for the game frame.
7. Save, then open the page in a private window to test. If the game shows a blank canvas or a SharedArrayBuffer error, re-check step 6.

The same ZIP runs on any static host if the server sends these two headers on every file.

* Cross-Origin-Opener-Policy with the value same-origin
* Cross-Origin-Embedder-Policy with the value require-corp

If a host cannot do that, add coi-serviceworker.js beside index.html or re-export with threads turned off (the web_nothreads template is already installed).

## Images

* Cover image (630 by 500 minimum, this one is 1260 by 1000) /workspace/duskrealm-rts/cover_final/shadow-of-the-fen-itch-cover.png
* Screenshots in this order
  1. /workspace/duskrealm-rts/previews/ui-title-screen.png
  2. /workspace/duskrealm-rts/previews/mission-01-polished-rts.png
  3. /workspace/duskrealm-rts/previews/mission-01-polished-eye-level.png
  4. /workspace/duskrealm-rts/previews/ui-pause-menu.png
* Extra shots if you want more (up to 8 look best)
  * /workspace/duskrealm-rts/previews/mission-04-captive-lamplighters.png
  * /workspace/duskrealm-rts/previews/mission-12-finale.png
  * /workspace/duskrealm-rts/previews/ui-selection-crest.png
  * /workspace/duskrealm-rts/previews/ui-credits.png

## Before you publish

* Check the screenshots show the final build, since the pause menu and title screen images should match the exported version.
* Play the browser build once from the itch.io draft page to confirm audio and fullscreen work.
