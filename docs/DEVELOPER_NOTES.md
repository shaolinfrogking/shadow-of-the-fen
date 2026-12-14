# Shadow of the Fen

An original dark fantasy low poly real time strategy campaign for Godot 4. The Lantern Wardens hold the Fenmarch against the Mirekin Horde across twelve missions. Every name, faction, story beat and asset here is original.

The look is retro PS1 and early 2000s low poly 3D. Midnight blues and royal purples, dark evergreen pinewoods, emerald Moonstone crystals, cyan creek water, warm amber lanterns and cottage windows under a starry purple sky.

## Run it

1. Install Godot 4.3 or newer (standard build, not .NET). On this box it lives at `/workspace/tools/godot/Godot_v4.3-stable_linux.x86_64`.
2. Open `/workspace/duskrealm-rts/project.godot` in the Godot project manager and press Play. The project uses the Compatibility renderer so it runs on almost any laptop.
3. From a terminal you can also run `godot --path /workspace/duskrealm-rts`.

The game opens on the title screen. Press Start Campaign for the Mission 1 briefing, then Light the lanterns to begin.

## Title screen

The title shows the Watch at the Moonlit Bridge artwork (`assets/ui/title_bg.png`) with the bronze and gold Shadow of the Fen lettering while the calm Cathedral in the Forest ambience plays. The menu has Start Campaign, Enter Password (the same rune password panel as in game), Credits and Quit. Quit is hidden in web builds. Esc closes the Password or Credits panel.

## Credits

The Credits panel lists the required Creative Commons Attribution 4.0 credit for "Darkness March" by Alexandr Zhelanov with its OpenGameArt and licence links, courtesy credits for the CC0 tracks by congusbongus and RandomMind, the original sound effects, the original game, code and art, the title artwork and Godot under the MIT licence. The text lives in `scripts/ui/CreditsDialog.gd`.

## Pause menu

Press Esc or click Menu in the top bar during a mission. The game freezes and the camera and unit hotkeys stop. The menu has Resume, a Music Volume slider, a Sound Effects Volume slider (both 0 to 100 and saved to `user://audio_settings.cfg`), Enter Password and Return to Title. Esc closes an open Password panel first, then the Pause menu. While placing a building Esc still cancels the placement first. The victory and defeat screens also have a Title button.

## Unit card crests

The selection card at the bottom of the screen shows a pixel crest for whatever is selected (Villager, Lantern Warden, Lantern Bearer, Keep, Homestead, Watchhouse, Moonstone Vein, each Mirekin unit and building, a mixed group crest and a lantern crest when nothing is selected). They live in `assets/ui/crests/`.

## Controls

| Action | Input |
| --- | --- |
| Select | Left click or drag a box |
| Move, mine gold, fell pine, build, return a load or attack | Right click |
| Pan the command camera | WASD or arrow keys |
| Zoom | Mouse wheel |
| Rotate | Q and E |
| Tilt | R and F |
| Toggle the eye level exploration camera | V or the Eye Level View button |
| Walk in eye level view | WASD with Shift to hurry, Q and E to turn, hold right mouse to look |
| Place a Homestead or Watchhouse | 1 or 2 with a Villager selected, then left click (right click or Esc cancels) |
| Train from the selected Keep or Watchhouse | T or the command button |
| Stop | X |
| Jump the camera | Click the minimap |
| Sound on or off | M or the Sound button on the HUD |
| Enter a mission password | P or the Password button in the top bar |
| Pause menu | Esc or the Menu button in the top bar |

## Mission 1  Lanterns of Thornwatch

Build 6 Homesteads and a Watchhouse while Mirekin scouting raids probe the settlement at about 2.5, 5.5 and 8.5 minutes. Slaying all 11 Mirekin raiders also wins. Losing the Keep is defeat.

## Useful command line options

Add these after `--`, for example `godot --path . -- --mission=3`. Any option that loads a mission or runs a test skips the title screen unless `--show-title` is added.

* `--mission=N` loads mission N (all twelve missions are playable from start to victory)
* `--autotest` plays Mission 1 automatically without rendering and prints the economy, fog and combat log (run headless with `--headless --fixed-fps 20`)
* `--check-all` builds every mission map from 1 to 12 and reports what is in each
* `--capture=PATH.png` and `--capture-eye=PATH.png` stage a live Mission 1 scene and save screenshots
* `--overview` makes the capture a high angle view of the fog of war
* `--no-fog` turns off fog of war
* `--password=CODE` starts the mission that a password unlocks
* `--passwordtest` checks that all 12 passwords are unique, resolve in any case with spaces around them, reject bad codes and load their missions
* `--show-title` forces the title screen, with `--show-credits` to open the Credits panel (useful with `--capture`)
* `--show-pause` and `--select-one=KIND` stage the Pause menu or a single selected unit for a `--capture`
* `--uitest` drives the title, credits, briefing, box select, right click orders, password panel and Pause menu with real Godot mouse and key events (run windowed under xvfb) and prints UITEST lines
* `--playtest` plays the loaded mission with a scripted test commander and prints a report, with `--limit=SECONDS`, `--kill-bearer` (Mission 5 escort failure), `--pt-debug` and `--capture-final=PATH.png`
* `--reachprobe` reports any enemy building, captive or objective area that cannot be walked to from the start
* `--focus-tile=X,Y` centres a `--capture` close on one tile with the fog lifted, for example `--mission=4 --focus-tile=57,55` for the captive lamplighters
* `--hide-end` hides the victory or defeat panel in a `--capture-final` shot
* `--audiotest` steps the MusicManager through ambient, combat, calm, every sound effect, mute and the victory stinger and reports each transition

Capture on a headless Linux box with
`LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1600x900 -- --capture=previews/mission-01-rts.png --capture-eye=previews/mission-01-eye-level.png`

## Campaign balance notes

* Roads that cross a creek always become bridges at least 2 tiles wide with straight links, so every camp, captive and objective can be reached on foot (check with `--reachprobe`).
* Mission 4 has a Moonstone Vein beside the Keep so lost Wardens can be replaced.
* Mission 5 has a third camp, Greywater Watch, guarding the end of the escort and the chasing raiders set off at 50 seconds.
* Mission 9 needs both objectives, so the walls must be held for the full five minutes.
* Mission 10 starts with 700 gold instead of 1000 and its war bands march from 200 seconds.
* Mission 11 has smaller garrisons and raids so it sits between Missions 10 and 12.
* Mission 12 has a bigger Citadel garrison, a Citadel Gate camp, six escalating raids from 120 seconds, amber braziers around the Citadel and stronger moonlight.
* Captive lamplighters and the Lantern Bearer are hooded robed figures carrying a glowing lantern staff, unlike the armoured Wardens.

## Passwords

Every mission has a short rune word password stored in `missions/campaign.json`, with helpers `CampaignManager.get_password_for_mission(n)` and `CampaignManager.resolve_password(code)` (returns 1 to 12 or -1, ignores case and surrounding spaces). Winning a mission shows the password for the next one on the victory screen, and winning Mission 12 shows the campaign complete message. Press P or click Password in the top bar at any time, or Have a password? on the mission briefing, to type a password and jump straight to that mission. Camera and hotkeys are paused while you type. All 12 passwords work at any time so any chapter can be replayed.

| Mission | Password |
|---|---|
| 1 Lanterns of Thornwatch | THORN |
| 2 The Hollow Chapel of Vesper Fen | VESPER |
| 3 Bells of Marrowmere | MARROW |
| 4 The Drowned Reliquary | DROWNED |
| 5 Embers in the Pines | EMBERS |
| 6 Hold the Obsidian Bridge | OBSIDIAN |
| 7 The Witch Grove of Hollowmere | HOLLOW |
| 8 Starfall Abbey | STARFALL |
| 9 The Siege of Gallowmere | GALLOWS |
| 10 The Ashen Causeway | CAUSEWAY |
| 11 March of the Last Lanterns | LANTERNS |
| 12 The Black Mire Citadel | CITADEL |

## Music and sound

`scripts/core/MusicManager.gd` is an autoload on the Music and SFX buses (`default_bus_layout.tres`). A mission opens on a looping ambient track, any blow struck by or against your forces crossfades into the combat march, and about 8 seconds after the last blow it crossfades back to the other ambient track. Victory and defeat fade the music and play a 15 second stinger. Sound effects go through `MusicManager.play_sfx(name)` with per sound rate limits so busy battles never become noisy. Every track, its creator, licence and the credit line are logged in `assets/audio/audio_licences.md`.

## Folder map

* `project.godot`  Godot 4 project set to the Compatibility renderer
* `scenes/Main.tscn`  entry scene
* `scripts/campaign/`  CampaignManager autoload and ObjectiveTracker
* `scripts/core/`  Main, GameWorld (grid, A star, economy), FogOfWar, CameraRig, RTSController, Defs
* `scripts/units/`  Unit, Villager, Warden, MirekinRaider
* `scripts/buildings/`  Building
* `scripts/ai/`  MirekinAI
* `scripts/world/`  LevelLoader and ResourceMine
* `scripts/ui/`  HUD, TitleScreen, PasswordDialog and CreditsDialog
* `scripts/tools/`  UITest input harness
* `assets/ui/`  title artwork and unit card crests
* `assets/audio/`  music (ambient, tension, combat, stingers), sound effects (ui, units, buildings, ambience) and audio_licences.md
* `art_pipeline/`  DuskPalette, PixelTextureFactory, LowPolyMeshFactory, shaders and the models drop folder
* `missions/`  campaign.json and mission_01.json to mission_12.json
* `previews/`  rendered screenshots

See PIPELINE.md for how the art and level pipeline works and how to author Missions 2 to 12.
