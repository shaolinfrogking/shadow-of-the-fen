<p align="center"><img src="itch_page_art/shadow-of-the-fen-banner-1260x420.png" width="900" alt="Shadow of the Fen"></p>

# Shadow of the Fen

An original dark fantasy real time strategy campaign with a retro low poly look. The Lantern Wardens must hold the Fenmarch against the Mirekin Horde across twelve missions, from the Lanterns of Thornwatch to the Black Mire Citadel.

**Play in your browser.** The latest low spec web build is attached to the [latest release](../../releases/latest).

**New in v1.1.** Smoother play with a big selection, a step by step guide on the first mission (press H to see it again) and a sword drawing loading bar.

## Features

* Twelve mission campaign with briefings, passwords and a finale
* Gather gold and pine, build Homesteads and Watchhouses and train Lantern Wardens
* Classic RTS command camera plus an eye level view for walking the fen
* Moonlit art direction in midnight blues, royal purples and warm amber lanterns
* Low, Medium and High graphics settings, with an automatic governor so it runs on older laptops
* Built in Godot 4.3 with the Compatibility renderer for WebGL2

## Screenshots

<table>
<tr><td><img src="previews/mission-01-polished-rts.png" width="260"></td><td><img src="previews/mission-01-polished-eye-level.png" width="260"></td><td><img src="previews/mission-01-fog-overview.png" width="260"></td></tr>
<tr><td><img src="previews/mission-04-captive-lamplighters.png" width="260"></td><td><img src="previews/mission-12-finale.png" width="260"></td><td><img src="previews/ui-credits.png" width="260"></td></tr>
</table>

## Controls

| Action | Input |
| --- | --- |
| Select | Left click or drag a box |
| Move, gather, build or attack | Right click |
| Pan the camera | WASD or arrow keys |
| Zoom, rotate and tilt | Mouse wheel, Q and E, R and F |
| Eye level view | V |
| Pause menu | Esc |
| Show the first mission tips again | H or Show Tutorial in the pause menu |

## Run from source

1. Install [Godot 4.3](https://godotengine.org/download) (standard build).
2. Open project.godot in the Godot project manager and press Play.
3. To export for the web use the "Web (HTML5)" preset. The build is single threaded so it needs no special server headers.

More detail lives in [docs/DEVELOPER_NOTES.md](docs/DEVELOPER_NOTES.md), [PERF_NOTES.md](PERF_NOTES.md), [PIPELINE.md](PIPELINE.md) and the [itch.io upload pack](docs/itch_upload_pack.md).

## Project structure

| Path | What it is |
| --- | --- |
| scripts/, scenes/ | Game code and scenes |
| missions/ | Campaign and the twelve mission files |
| assets/ | Audio, music and UI art |
| art_pipeline/, art_references/, candidates/ | Art generation pipeline and references |
| cover_final/, cover_concepts/, itch_page_art/ | Cover art and store page images |
| previews/ | Screenshots |

## Credits

Created by **Paul Froggatt** ([@shaolinfrogking](https://x.com/shaolinfrogking)).

Music includes "Darkness March" by Alexandr Zhelanov (CC BY 4.0, via OpenGameArt) and CC0 tracks by congusbongus and RandomMind. See [assets/audio/audio_licences.md](assets/audio/audio_licences.md). Made with the [Godot Engine](https://godotengine.org) (MIT licence).

## Licence

© 2026 Paul Froggatt. All rights reserved. This is a commercial creative work and is not open source. Please do not copy, redistribute or reuse any part of it without written permission.

Third party music keeps its own licence as listed above.
