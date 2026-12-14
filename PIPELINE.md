# Shadow of the Fen  art and level pipeline

Every mission is data. A mission is one JSON file in `missions/` and LevelLoader turns it into a lit, textured, playable map using the shared art pipeline. Nothing is hand placed in the editor, so every mission automatically gets the same palette, pixel textures, lighting, lanterns and fog of war.

## 1  The shared look

* **DuskPalette.gd** holds every colour. Midnight, indigo, royal purple, evergreen, emerald, neon green, cyan, amber, team blue and Mirekin green all come from here. Change a colour once and the whole campaign follows.
* **PixelTextureFactory.gd** paints 32 by 32 pixel textures at runtime (grass, forest floor, cobble, dirt, mire, riverbed, planks, shingles, thatch, stone bricks, bark, needles, rock, cloth, metal, Mirekin skin, crystal, hide). It also composes each map's terrain into one atlas at 16 pixels per tile with dithered edges between surfaces.
* **LowPolyMeshFactory.gd** builds every prefab from flat shaded boxes, cylinders, cones, gable roofs, crystals and rocks. A Builder merges each prefab into one multi surface mesh so even big maps stay cheap. Prefabs include the Keep, Homestead, Watchhouse, Moonstone Vein, streetlamp, bridge, pine tree variants, Mire Hut, Bone Totem, Mirekin Stronghold, scaffolding and the Villager, Lantern Warden, Mirekin Raider and Mire Brute models.
* **shaders/dusk_surface.gdshader** is the master surface. It samples textures with nearest filtering for crisp pixels, adds lantern emission with a gentle flicker pulse, a team coloured rim glow so units read clearly at night and the fog of war shroud.
* **shaders/night_sky.gdshader** paints the indigo zenith, royal purple horizon glow, twinkling pixel stars and the moon with its halo.
* **shaders/water.gdshader** gives creeks their cyan ripples and pixel sparkle.
* Lighting is a cool moonlight DirectionalLight, purple ambient colour, exponential distance fog in deep violet, filmic tonemapping and glow so lanterns and windows bloom. Every lantern OmniLight joins the `dusk_lanterns` group and GameWorld makes them flicker.

## 2  Mission file format

```
id, key, number_text, title, act, theme, playable, briefing [paragraphs], victory_text
map        { size [w, h], seed }
terrain    { height_amp, height_frequency, timber_per_tree,
             roads [ { points [[x,y],...], width } ],
             creeks [ { points, width } ],            roads crossing creeks become bridges automatically
             forests [ { rect [x,y,w,h], density } ],
             forest_noise { density, threshold },     procedural woodland anywhere else
             clearings [[x,y,w,h]], dirt [[x,y,w,h]], mire [[x,y,w,h]],
             lanterns [[x,y]], road_lantern_spacing, max_road_lanterns }
mines      [ { tile [x,y], gold } ]                   each Moonstone Vein is 3 by 3 tiles
player     { start_tile, resources { gold, timber },
             buildings [ { kind, tile, complete } ], units [ { kind, tile, count, tag } ] }
captives   [ { kind, tile, count, tag } ]             freed when a Warden comes near
enemy      { camps [ { name, tile, radius, leash, buildings [...], units [ { kind, count } ] } ],
             raids [ { time, camp or from [x,y], units [...], message } ] }
objectives [ { id, type, kind, tag, area, count, required, victory_alone, text, short } ]
defeat     { lose_building, lose_unit_tag }
environment{ fog_density, ambient_energy, moon_energy, exposure, glow, moon_dir }
showcase   { rts_focus, rts_yaw, rts_dist, rts_tilt, eye_pos, eye_yaw, eye_pitch }   optional camera for captures
```

Tiles are 2 metres. Coordinates are tile coordinates with x to the east and y to the south.

Objective types the tracker understands today are build, kill, destroy_all, destroy_building, survive, rescue, escort and reach. Required objectives must all be met for victory. An objective with victory_alone wins on its own.

## 3  Authoring Missions 2 to 12 step by step

1. Open `missions/mission_NN.json`. Each one already has its title, briefing, theme, map size, roads, creeks, forests, mines, starting forces, Mirekin camps, raid schedule, objectives and unlock chain.
2. Play it straight away with `godot --path . -- --mission=NN` to see the generated map.
3. Adjust the layout. Move roads and creeks by editing their points, carve clearings for bases, paint mire around Mirekin camps and add lanterns where the player should feel safe.
4. Balance the economy with starting resources, mine gold and timber per tree, then tune raids by time and size.
5. Set `playable` to true in the mission and in `campaign.json`, run `--reachprobe` and a `--playtest` on the mission, and list any `braziers` tiles under `terrain` for extra firelight.
6. Run `godot --headless --path . -- --check-all` to make sure every map still builds.
7. Capture fresh previews with the xvfb command in README.md and look at them before sharing.

New units go in `Defs.UNITS` with a model in `LowPolyMeshFactory.unit_model`. New buildings go in `Defs.BUILDINGS` with a model in `LowPolyMeshFactory.building_model`. New objective types go in `ObjectiveTracker.evaluate`.

## 4  Dropping in Blender models

Any prefab can be replaced by a hand made model without touching code.

1. Model in Blender with low poly counts (a few hundred triangles for units, under two thousand for buildings).
2. Use small textures (32 to 128 pixels) and set them to Closest interpolation for the pixel look.
3. Put the origin at the base centre. One Blender unit is one metre and one map tile is 2 metres, so a Homestead footprint is 4 by 4 and a Keep or Watchhouse is 6 by 6.
4. Export as glTF Binary (.glb) and save it in `art_pipeline/models/` using the prefab key as the file name, for example `homestead.glb`, `keep.glb`, `watchhouse.glb`, `mine.glb`, `villager.glb`, `warden.glb` or `raider.glb`.
5. Open the project in Godot once so it imports, then play. LowPolyMeshFactory picks up the .glb automatically. For lantern glow inside a model, add an OmniLight3D in the imported scene.
6. To keep the fog of war and palette on a custom model, set its materials to a ShaderMaterial using `art_pipeline/shaders/dusk_surface.gdshader` and call `LowPolyMeshFactory.register_fow(material)`.

## 5  Verifying

* `godot --headless --path . -- --check-all` builds all twelve maps.
* `godot --headless --path . --fixed-fps 20 -- --autotest` plays Mission 1 to victory on its own and prints gathered gold and timber, fog explored tiles, raiders slain and the objective results.
* The capture command renders real screenshots into `previews/`.
