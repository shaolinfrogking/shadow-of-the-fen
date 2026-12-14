# Shadow of the Fen, Cover Art Plan

Official game title, "Shadow of the Fen". The earlier working title stays title only and is not the game name. Status, Paul picked Concept 2, Watch at the Moonlit Bridge, as the official cover on 12 Dec 2026 and the final cover package has been produced in `/workspace/duskrealm-rts/cover_final/`.

## Final cover package (Paul's pick, Concept 2)

The master key art is a refined version of Concept 2 with the same composition and style. The oversized giant horned silhouettes above the trees were replaced with small shadowy horned Mirekin Raiders with glowing green eyes, half hidden among the dark pines and mist. It has no frogs, no text and no logos.

* `/workspace/duskrealm-rts/cover_final/shadow-of-the-fen-key-art-clean.png`, clean master key art with no text, portrait 3 by 4 at 1728 by 2304 px, upscaled from the refined art with light sharpening.
* `/workspace/duskrealm-rts/cover_final/shadow-of-the-fen-cover-portrait.png`, final portrait cover at 1728 by 2304 px with the SHADOW OF THE FEN title set on two lines in the upper sky (typography restyled on 12 Dec 2026, see below).
* `/workspace/duskrealm-rts/cover_final/shadow-of-the-fen-itch-cover.png`, final itch.io banner at 1260 by 1000 px (the 63 by 50 itch.io ratio), a wide version of the same scene with the same title lockup placed left of the moon (typography restyled on 12 Dec 2026, see below).

### Title typography restyle (12 Dec 2026)

Paul asked for a more genuine dark fantasy title treatment. Both covers now use Cinzel Decorative Bold, set as SHADOW on the top line and OF THE FEN below, flanked by fine antique gold hairline dividers with small diamond accents. The letters have a weathered antique gold metallic finish, a hammered bronze to burnished gold vertical gradient with lantern lit highlights and darker oxidised bronze shadows, subtle micro scratches, patina speckle and slight edge wear kept inside the letterforms, a sculpted dark iron bevel and outline, a warm amber lantern glow halo and a deep dark shadow. The artwork underneath is unchanged. The previous covers are backed up in `/workspace/sotf-cover-work/v1_backup/`.

## Concept directions (12 Dec 2026)

All three are portrait 3 by 4 (864 by 1152 px) in the faceted low poly 3D style of the Mission 1 prototype, with no frogs, no text, no logos and no watermarks. They live in `cover_concepts/shadow-of-the-fen/`.

1. **The Lantern Keep** (`shadow-of-the-fen/sotf-concept-01-lantern-keep.jpg`). Heroic view of a cloaked, armoured Lantern Warden captain in a conical steel helm raising a glowing amber iron lantern and holding a sword, on a cobbled road in front of the stone Keep with conical towers and warm windowed timber cottages, amber streetlamps, dark pines, neon green fen mist and a huge full moon in a starry purple sky.
2. **Watch at the Moonlit Bridge** (`shadow-of-the-fen/sotf-concept-02-moonlit-bridge.jpg`). Over the shoulder view behind a lone Lantern Warden holding an amber lantern on a plank and stone bridge over cyan green water, looking toward a misty moonlit Keep and cottages while giant shadowy horned Mirekin Raider silhouettes with glowing green eyes loom above the pine forest under a full moon.
3. **Clash by the Moonstone Vein** (`shadow-of-the-fen/sotf-concept-03-moonstone-clash.jpg`). Battle in a misty clearing beside glowing neon green and gold Moonstone crystals, two Lantern Wardens (one carrying a lantern) facing advancing horned green eyed Mirekin Raiders, with an amber lit timber and stone watchpost and the stone Keep on a pine hill behind under a crescent moon and violet sky.

## Retired concepts

The earlier frog concepts in the parent folder are retired because the frog is not part of the game. They are kept only for reference and should not be used for the final cover.

* `concept-01-lantern-throne.jpg`, The Lantern Throne (retired)
* `concept-02-moonlit-bridge.jpg`, Commander at the Moonlit Bridge (retired)
* `concept-03-mire-crown.jpg`, The Mire Crown (retired)
* `alt-painted-pixel-style/`, the painted pixel first pass of the same three frog scenes (retired)

## Reusable Godot files for the final cover

The Mission 1 prototype now exists in `/workspace/duskrealm-rts/`, so an in engine version of the cover could still be rendered from the real game assets if Paul ever wants one.

| Cover need | Real Godot file to reuse |
| --- | --- |
| Characters, buildings, pines, streetlamps, bridge and Moonstone Vein | `art_pipeline/LowPolyMeshFactory.gd` (`unit_model` for Warden and Mirekin Raider, `building_model` for Keep, Homestead and Watchhouse, `pine_mesh`, `streetlamp`, `bridge_tile`, `moonstone_mine`) |
| Pixel textures for stone, planks, shingles, cloth and metal | `art_pipeline/PixelTextureFactory.gd` |
| Palette colours such as amber, emerald, gold and neon green | `art_pipeline/DuskPalette.gd` |
| Starry purple night sky and moon | `art_pipeline/shaders/night_sky.gdshader` |
| Water under the bridge | `art_pipeline/shaders/water.gdshader` |
| Faceted low poly surfaces, glow and rim light | `art_pipeline/shaders/dusk_surface.gdshader` |
| Mission 1 layout for the Keep, cottages, lamps and pines | `scripts/world/LevelLoader.gd` with `missions/` mission files |

Suggested approach for an in engine version, load or stage the scene in Godot 4.3 from these assets, add a portrait cover camera, tune the fog, mist and lantern lights, turn off the HUD, render a high resolution still and then add the Shadow of the Fen title typography separately. Not started, the final cover was made from the chosen concept art instead.
