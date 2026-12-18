class_name LevelLoader
extends RefCounted
## Builds any Shadow of the Fen mission map from its mission_XX.json definition.
## Order of work  tiles (mire, dirt, camps, mines, creeks, roads and bridges), forests, heights,
## faceted terrain mesh with a composed pixel texture, water, bridges, pine forests, Moonstone Veins,
## lanterns, sky and atmosphere, then the player and Mirekin starting forces.

const FOREST_CHUNK := 12
const SKY_SHADER := preload("res://art_pipeline/shaders/night_sky.gdshader")
const WATER_SHADER := preload("res://art_pipeline/shaders/water.gdshader")
const PX_PER_TILE := 16
const CHUNK := 8  # smaller terrain chunks so every lantern pool lights the cobbles (Compatibility renderer caps lights per mesh)

static func build(world: GameWorld, m: Dictionary, env_parent: Node) -> void:
	var map: Dictionary = m.get("map", {})
	var size: Array = map.get("size", [64, 64])
	world.setup_grid(int(size[0]), int(size[1]))
	world.mission = m
	var rng := RandomNumberGenerator.new()
	rng.seed = int(map.get("seed", 1))
	var terrain: Dictionary = m.get("terrain", {})
	var reserved: Array = []
	for r in terrain.get("clearings", []):
		reserved.append(_rect(r))
	_paint_rects(world, terrain.get("dirt", []), Defs.Tile.DIRT)
	_paint_rects(world, terrain.get("mire", []), Defs.Tile.MIRE)
	var enemy: Dictionary = m.get("enemy", {})
	for camp in enemy.get("camps", []):
		var ct := _v2i(camp["tile"])
		var rad := int(camp.get("radius", 5))
		_paint_circle(world, ct, rad, Defs.Tile.MIRE)
		reserved.append(Rect2i(ct - Vector2i(rad + 1, rad + 1), Vector2i(rad * 2 + 3, rad * 2 + 3)))
	for mn in m.get("mines", []):
		var mt := _v2i(mn["tile"])
		reserved.append(Rect2i(mt - Vector2i(2, 2), Vector2i(7, 8)))
		for y in 3:
			for x in 3:
				world.set_tile(mt + Vector2i(x, y), Defs.Tile.MINE)
	var pl: Dictionary = m.get("player", {})
	for b in pl.get("buildings", []):
		var bt := _v2i(b["tile"])
		var bs: int = Defs.BUILDINGS[b["kind"]]["size"]
		reserved.append(Rect2i(bt - Vector2i(2, 2), Vector2i(bs + 4, bs + 4)))
	for c in terrain.get("creeks", []):
		_paint_line(world, c["points"], int(c.get("width", 2)), Defs.Tile.WATER, false)
	for r in terrain.get("roads", []):
		_paint_line(world, r["points"], int(r.get("width", 1)), Defs.Tile.ROAD, true)
	_widen_bridges(world)
	_forests(world, terrain, rng, reserved)
	_heights(world, terrain, rng, m)
	_terrain_mesh(world, rng)
	_outer_ground(world, rng)
	_water_mesh(world)
	_bridges(world)
	_trees(world, rng, int(terrain.get("timber_per_tree", 100)))
	for mn in m.get("mines", []):
		var mine := ResourceMine.new()
		mine.setup(world, _v2i(mn["tile"]), int(mn.get("gold", 5000)))
		world.props_root.add_child(mine)
		mine.position = mine.center()
		world.mines.append(mine)
		for y in 3:
			for x in 3:
				world.set_blocked(mine.origin + Vector2i(x, y), true)
	_lanterns(world, terrain, rng)
	_braziers(world, terrain)
	_environment(env_parent, m.get("environment", {}))
	world.rebuild_astar()
	_spawn_forces(world, m)
	world.refresh_lanterns()

## Every road crossing water becomes a solid bridge at least 2 tiles wide with orthogonal links.
## A thin diagonal road over a creek used to leave bridge tiles touching only at their corners,
## which A star refuses to cut past water, so whole camps sat behind an uncrossable creek.
static func _widen_bridges(world: GameWorld) -> void:
	var w := world.w
	var h := world.h
	var tiles := world.tiles
	var T_ROAD := Defs.Tile.ROAD
	var T_BRIDGE := Defs.Tile.BRIDGE
	var T_WATER := Defs.Tile.WATER
	# 1  close corner only links between road or bridge tiles
	for pass_i in 2:
		for y in h:
			var row := y * w
			for x in w - 1:
				var k := tiles[row + x]
				if k != T_ROAD and k != T_BRIDGE:
					continue
				if y + 1 < h:
					var kn := tiles[row + w + x + 1]
					if (kn == T_ROAD or kn == T_BRIDGE) and tiles[row + x + 1] == T_WATER and tiles[row + w + x] == T_WATER:
						tiles[row + x + 1] = T_BRIDGE
				if y - 1 >= 0:
					var kn2 := tiles[row - w + x + 1]
					if (kn2 == T_ROAD or kn2 == T_BRIDGE) and tiles[row + x + 1] == T_WATER and tiles[row - w + x] == T_WATER:
						tiles[row + x + 1] = T_BRIDGE
	# 2  widen every bridge to at least 2 tiles across
	var orig: PackedVector2Array = PackedVector2Array()
	for y in h:
		var row := y * w
		for x in w:
			if tiles[row + x] == T_BRIDGE:
				orig.append(Vector2(x, y))
	for v in orig:
		var x := int(v.x)
		var y := int(v.y)
		var row := y * w
		if x + 1 < w and tiles[row + x + 1] == T_WATER:
			tiles[row + x + 1] = T_BRIDGE
		if y + 1 < h and tiles[row + w + x] == T_WATER:
			tiles[row + w + x] = T_BRIDGE

# ------------------------------------------------------------------ helpers
static func _v2i(a) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))

static func _rect(a) -> Rect2i:
	return Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))

static func _paint_rects(world: GameWorld, rects: Array, t: int) -> void:
	for r in rects:
		var rr := _rect(r)
		for y in range(rr.position.y, rr.end.y):
			for x in range(rr.position.x, rr.end.x):
				world.set_tile(Vector2i(x, y), t)

static func _paint_circle(world: GameWorld, c: Vector2i, r: int, t: int) -> void:
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if x * x + y * y <= r * r:
				world.set_tile(c + Vector2i(x, y), t)

static func _paint_line(world: GameWorld, pts: Array, width: int, t: int, is_road: bool) -> void:
	for i in range(pts.size() - 1):
		var a := Vector2(float(pts[i][0]), float(pts[i][1]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
		var steps := int(ceil(a.distance_to(b) * 2.0)) + 1
		for s in steps + 1:
			var p := a.lerp(b, float(s) / float(steps))
			for oy in range(0, width):
				for ox in range(0, width):
					var tt := Vector2i(int(floor(p.x)) + ox - width / 2, int(floor(p.y)) + oy - width / 2)
					if not world.in_bounds(tt):
						continue
					var cur := world.tile_type(tt)
					if is_road:
						if cur == Defs.Tile.WATER or cur == Defs.Tile.BRIDGE:
							world.set_tile(tt, Defs.Tile.BRIDGE)
						elif cur != Defs.Tile.MINE:
							world.set_tile(tt, Defs.Tile.ROAD)
					else:
						if cur != Defs.Tile.MINE:
							world.set_tile(tt, t)

static func _is_reserved(t: Vector2i, reserved: Array) -> bool:
	for r in reserved:
		if r.has_point(t):
			return true
	return false

static func _forests(world: GameWorld, terrain: Dictionary, rng: RandomNumberGenerator, reserved: Array) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.09
	var fn: Dictionary = terrain.get("forest_noise", {})
	var fn_density := float(fn.get("density", 0.0))
	var fn_threshold := float(fn.get("threshold", 0.35))
	var forest_rects: Array[Rect2i] = []
	var forest_dens: PackedFloat32Array = PackedFloat32Array()
	for fr in terrain.get("forests", []):
		forest_rects.append(_rect(fr["rect"]))
		forest_dens.append(float(fr.get("density", 0.75)))
	var fcount := forest_rects.size()
	var rcount := reserved.size()
	var w := world.w
	var h := world.h
	var tiles := world.tiles
	var T_GRASS := Defs.Tile.GRASS
	var T_DIRT := Defs.Tile.DIRT
	var T_ROAD := Defs.Tile.ROAD
	var T_BRIDGE := Defs.Tile.BRIDGE
	var T_FOREST := Defs.Tile.FOREST
	for y in h:
		var row := y * w
		for x in w:
			var cur := tiles[row + x]
			if cur != T_GRASS and cur != T_DIRT:
				continue
			var is_res := false
			for ri in rcount:
				var rr: Rect2i = reserved[ri]
				if x >= rr.position.x and x < rr.end.x and y >= rr.position.y and y < rr.end.y:
					is_res = true
					break
			if is_res:
				continue
			var chance := 0.0
			for fi in fcount:
				var frr := forest_rects[fi]
				if x >= frr.position.x and x < frr.end.x and y >= frr.position.y and y < frr.end.y:
					chance = maxf(chance, forest_dens[fi])
			if fn_density > 0.0 and noise.get_noise_2d(x, y) > fn_threshold:
				chance = maxf(chance, fn_density)
			if chance > 0.0:
				var nr := false
				if x + 1 < w and (tiles[row + x + 1] == T_ROAD or tiles[row + x + 1] == T_BRIDGE):
					nr = true
				elif x > 0 and (tiles[row + x - 1] == T_ROAD or tiles[row + x - 1] == T_BRIDGE):
					nr = true
				elif y + 1 < h and (tiles[row + w + x] == T_ROAD or tiles[row + w + x] == T_BRIDGE):
					nr = true
				elif y > 0 and (tiles[row - w + x] == T_ROAD or tiles[row - w + x] == T_BRIDGE):
					nr = true
				if nr:
					chance *= 0.25
			if rng.randf() < chance:
				tiles[row + x] = T_FOREST

static func _near_road(world: GameWorld, t: Vector2i) -> bool:
	for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var k := world.tile_type(t + n)
		if k == Defs.Tile.ROAD or k == Defs.Tile.BRIDGE:
			return true
	return false

static func _corner_tiles(world: GameWorld, cx: int, cz: int) -> Array:
	var out: Array = []
	for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		var t: Vector2i = Vector2i(cx, cz) + d
		if world.in_bounds(t):
			out.append(world.tile_type(t))
	return out

static func _heights(world: GameWorld, terrain: Dictionary, rng: RandomNumberGenerator, m: Dictionary) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = float(terrain.get("height_frequency", 0.05))
	noise.fractal_octaves = 3
	var amp := float(terrain.get("height_amp", 1.2))
	world.water_level = -0.45
	world.deck_height = world.water_level + 0.75
	var w := world.w
	var h := world.h
	var tiles := world.tiles
	var heights := world.heights
	var wl := world.water_level
	var dh := world.deck_height
	var T_WATER := Defs.Tile.WATER
	var T_BRIDGE := Defs.Tile.BRIDGE
	var T_ROAD := Defs.Tile.ROAD
	var T_FOREST := Defs.Tile.FOREST
	for cz in h + 1:
		var hrow := cz * (w + 1)
		var y0_ok := cz > 0
		var y1_ok := cz < h
		var r0 := (cz - 1) * w
		var r1 := cz * w
		for cx in w + 1:
			var hgt := 0.35 + noise.get_noise_2d(cx, cz) * amp
			var n_total := 0
			var n_water := 0
			var n_bridge := 0
			var n_road := 0
			var n_forest := 0
			var x0_ok := cx > 0
			var x1_ok := cx < w
			if y0_ok and x0_ok:
				n_total += 1
				var k := tiles[r0 + cx - 1]
				if k == T_WATER: n_water += 1
				elif k == T_BRIDGE: n_bridge += 1
				elif k == T_ROAD: n_road += 1
				elif k == T_FOREST: n_forest += 1
			if y0_ok and x1_ok:
				n_total += 1
				var k := tiles[r0 + cx]
				if k == T_WATER: n_water += 1
				elif k == T_BRIDGE: n_bridge += 1
				elif k == T_ROAD: n_road += 1
				elif k == T_FOREST: n_forest += 1
			if y1_ok and x0_ok:
				n_total += 1
				var k := tiles[r1 + cx - 1]
				if k == T_WATER: n_water += 1
				elif k == T_BRIDGE: n_bridge += 1
				elif k == T_ROAD: n_road += 1
				elif k == T_FOREST: n_forest += 1
			if y1_ok and x1_ok:
				n_total += 1
				var k := tiles[r1 + cx]
				if k == T_WATER: n_water += 1
				elif k == T_BRIDGE: n_bridge += 1
				elif k == T_ROAD: n_road += 1
				elif k == T_FOREST: n_forest += 1
			if n_road > 0:
				hgt = 0.3 + (hgt - 0.3) * 0.35
			if n_forest == n_total:
				hgt += 0.25
			if n_water + n_bridge == n_total and n_water > 0:
				hgt = wl - 0.7
			elif n_water > 0 or n_bridge > 0:
				hgt = clampf(hgt, wl + 0.25, wl + 0.55)
				if n_bridge > 0 and n_road > 0:
					hgt = dh - 0.08
			heights[hrow + cx] = hgt
	# Flatten pre placed building pads so foundations sit cleanly
	for b in m.get("player", {}).get("buildings", []):
		_flatten(world, _v2i(b["tile"]), int(Defs.BUILDINGS[b["kind"]]["size"]))
	for camp in m.get("enemy", {}).get("camps", []):
		for b in camp.get("buildings", []):
			_flatten(world, _v2i(b["tile"]), int(Defs.BUILDINGS[b["kind"]]["size"]))
	for mn in m.get("mines", []):
		_flatten(world, _v2i(mn["tile"]), 3)

static func _flatten(world: GameWorld, o: Vector2i, s: int) -> void:
	var avg := 0.0
	for y in s + 1:
		for x in s + 1:
			avg += world.corner_h(o.x + x, o.y + y)
	avg /= float((s + 1) * (s + 1))
	for y in s + 1:
		for x in s + 1:
			world.set_corner_h(o.x + x, o.y + y, avg)

static func _tile_key(world: GameWorld, t: Vector2i) -> String:
	match world.tile_type(t):
		Defs.Tile.ROAD:
			return "cobble"
		Defs.Tile.FOREST:
			return "forest_floor"
		Defs.Tile.WATER, Defs.Tile.BRIDGE:
			return "riverbed"
		Defs.Tile.MIRE:
			return "mire"
		Defs.Tile.DIRT, Defs.Tile.MINE:
			return "dirt"
	return "grass"

static func _terrain_mesh(world: GameWorld, rng: RandomNumberGenerator) -> void:
	var keys := PackedStringArray()
	keys.resize(world.w * world.h)
	for y in world.h:
		for x in world.w:
			keys[y * world.w + x] = _tile_key(world, Vector2i(x, y))
	var img := PixelTextureFactory.compose_terrain(world.w, world.h, keys, PX_PER_TILE, rng.randi())
	var tex := ImageTexture.create_from_image(img)
	var mat := ShaderMaterial.new()
	mat.shader = LowPolyMeshFactory.SURFACE_SHADER
	mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("use_texture", true)
	mat.set_shader_parameter("tint", Color(1, 1, 1))
	LowPolyMeshFactory.register_fow(mat)
	var ws := world.world_size()
	var root := Node3D.new()
	root.name = "Terrain"
	world.props_root.add_child(root)
	var inv_wsx := 1.0 / ws.x
	var inv_wsy := 1.0 / ws.y
	var hw := world.w + 1
	var heights := world.heights
	var tile_s := Defs.TILE
	for cy in range(0, world.h, CHUNK):
		var y_end := mini(cy + CHUNK, world.h)
		for cx in range(0, world.w, CHUNK):
			var x_end := mini(cx + CHUNK, world.w)
			var n_verts := (y_end - cy) * (x_end - cx) * 6
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var uvs := PackedVector2Array()
			verts.resize(n_verts)
			norms.resize(n_verts)
			uvs.resize(n_verts)
			var vi := 0
			for y in range(cy, y_end):
				var z0 := y * tile_s
				var z1 := (y + 1) * tile_s
				var v0 := z0 * inv_wsy
				var v1 := z1 * inv_wsy
				var hr0 := y * hw
				var hr1 := (y + 1) * hw
				for x in range(cx, x_end):
					var x0 := x * tile_s
					var x1 := (x + 1) * tile_s
					var u0 := x0 * inv_wsx
					var u1 := x1 * inv_wsx
					var p00 := Vector3(x0, heights[hr0 + x], z0)
					var p10 := Vector3(x1, heights[hr0 + x + 1], z0)
					var p01 := Vector3(x0, heights[hr1 + x], z1)
					var p11 := Vector3(x1, heights[hr1 + x + 1], z1)
					var u00 := Vector2(u0, v0)
					var u10 := Vector2(u1, v0)
					var u01 := Vector2(u0, v1)
					var u11 := Vector2(u1, v1)
					if ((x + y) & 1) == 0:
						var n1 := (p11 - p00).cross(p10 - p00).normalized()
						if n1.y < 0.0:
							n1 = -n1
							verts[vi] = p00; norms[vi] = n1; uvs[vi] = u00; vi += 1
							verts[vi] = p11; norms[vi] = n1; uvs[vi] = u11; vi += 1
							verts[vi] = p10; norms[vi] = n1; uvs[vi] = u10; vi += 1
						else:
							verts[vi] = p00; norms[vi] = n1; uvs[vi] = u00; vi += 1
							verts[vi] = p10; norms[vi] = n1; uvs[vi] = u10; vi += 1
							verts[vi] = p11; norms[vi] = n1; uvs[vi] = u11; vi += 1
						var n2 := (p01 - p00).cross(p11 - p00).normalized()
						if n2.y < 0.0:
							n2 = -n2
							verts[vi] = p00; norms[vi] = n2; uvs[vi] = u00; vi += 1
							verts[vi] = p01; norms[vi] = n2; uvs[vi] = u01; vi += 1
							verts[vi] = p11; norms[vi] = n2; uvs[vi] = u11; vi += 1
						else:
							verts[vi] = p00; norms[vi] = n2; uvs[vi] = u00; vi += 1
							verts[vi] = p11; norms[vi] = n2; uvs[vi] = u11; vi += 1
							verts[vi] = p01; norms[vi] = n2; uvs[vi] = u01; vi += 1
					else:
						var n1 := (p01 - p00).cross(p10 - p00).normalized()
						if n1.y < 0.0:
							n1 = -n1
							verts[vi] = p00; norms[vi] = n1; uvs[vi] = u00; vi += 1
							verts[vi] = p01; norms[vi] = n1; uvs[vi] = u01; vi += 1
							verts[vi] = p10; norms[vi] = n1; uvs[vi] = u10; vi += 1
						else:
							verts[vi] = p00; norms[vi] = n1; uvs[vi] = u00; vi += 1
							verts[vi] = p10; norms[vi] = n1; uvs[vi] = u10; vi += 1
							verts[vi] = p01; norms[vi] = n1; uvs[vi] = u01; vi += 1
						var n2 := (p01 - p10).cross(p11 - p10).normalized()
						if n2.y < 0.0:
							n2 = -n2
							verts[vi] = p10; norms[vi] = n2; uvs[vi] = u10; vi += 1
							verts[vi] = p01; norms[vi] = n2; uvs[vi] = u01; vi += 1
							verts[vi] = p11; norms[vi] = n2; uvs[vi] = u11; vi += 1
						else:
							verts[vi] = p10; norms[vi] = n2; uvs[vi] = u10; vi += 1
							verts[vi] = p11; norms[vi] = n2; uvs[vi] = u11; vi += 1
							verts[vi] = p01; norms[vi] = n2; uvs[vi] = u01; vi += 1
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, mat)
			var mi := LowPolyMeshFactory.instance(mesh, "Chunk_%d_%d" % [cx, cy])
			root.add_child(mi)

static func _outer_ground(world: GameWorld, rng: RandomNumberGenerator) -> void:
	var ws := world.world_size()
	var b := LowPolyMeshFactory.Builder.new()
	var m := LowPolyMeshFactory.mat("forest_floor", Color(0.6, 0.6, 0.75), Vector2(1, 1), Color.BLACK, 0.0, Color.BLACK, 0.0, 0.0, false)
	var st := b.st(m)
	var pad := 160.0
	var y := -0.1
	var rects := [Rect2(-pad, -pad, ws.x + pad * 2, pad), Rect2(-pad, ws.y, ws.x + pad * 2, pad), Rect2(-pad, 0, pad, ws.y), Rect2(ws.x, 0, pad, ws.y)]
	for r in rects:
		var a := Vector3(r.position.x, y, r.position.y)
		var c := Vector3(r.end.x, y, r.end.y)
		LowPolyMeshFactory.quad(st, a, Vector3(c.x, y, a.z), c, Vector3(a.x, y, c.z), Vector2(a.x, a.z) * 0.25, Vector2(c.x, a.z) * 0.25, Vector2(c.x, c.z) * 0.25, Vector2(a.x, c.z) * 0.25, Vector3(a.x, -10, a.z))
	world.props_root.add_child(LowPolyMeshFactory.instance(b.commit(), "OuterGround"))
	# A dark ring of pines beyond the map edge gives the horizon its forest silhouette
	var xfs: Array = []
	for i in 420:
		var side := i % 4
		var along := rng.randf()
		var depth := rng.randf_range(1.0, 26.0)
		var p := Vector3.ZERO
		match side:
			0:
				p = Vector3(along * ws.x, y, -depth)
			1:
				p = Vector3(along * ws.x, y, ws.y + depth)
			2:
				p = Vector3(-depth, y, along * ws.y)
			_:
				p = Vector3(ws.x + depth, y, along * ws.y)
		var s := rng.randf_range(1.2, 2.3)
		xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(1.0, 1.4), s)), p))
	# Split the ring into blocks along each edge so blocks behind the camera are culled
	var hroot := Node3D.new()
	hroot.name = "HorizonPines"
	world.props_root.add_child(hroot)
	var blocks := {}
	for i in xfs.size():
		var o: Vector3 = xfs[i].origin
		var bk := Vector2i(int(floor(o.x / 32.0)), int(floor(o.z / 32.0)))
		if not blocks.has(bk):
			blocks[bk] = []
		blocks[bk].append(xfs[i])
	var bkeys := blocks.keys()
	bkeys.sort()
	for bk in bkeys:
		var bl: Array = blocks[bk]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = LowPolyMeshFactory.pine_mesh(1)
		mm.instance_count = bl.size()
		for i in bl.size():
			mm.set_instance_transform(i, bl[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hroot.add_child(mmi)

static func _water_mesh(world: GameWorld) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for y in world.h:
		for x in world.w:
			var k := world.tile_type(Vector2i(x, y))
			if k != Defs.Tile.WATER and k != Defs.Tile.BRIDGE:
				continue
			count += 1
			var wl := world.water_level
			var a := Vector3(x * Defs.TILE - 0.6, wl, y * Defs.TILE - 0.6)
			var c := Vector3((x + 1) * Defs.TILE + 0.6, wl, (y + 1) * Defs.TILE + 0.6)
			LowPolyMeshFactory.quad(st, a, Vector3(c.x, wl, a.z), c, Vector3(a.x, wl, c.z), Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1), Vector3(a.x, wl - 5.0, a.z))
	if count == 0:
		return
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	LowPolyMeshFactory.register_fow(mat)
	mesh.surface_set_material(0, mat)
	world.props_root.add_child(LowPolyMeshFactory.instance(mesh, "Water"))

static func _bridges(world: GameWorld) -> void:
	for y in world.h:
		for x in world.w:
			var t := Vector2i(x, y)
			if world.tile_type(t) != Defs.Tile.BRIDGE:
				continue
			var along_x := world.tile_type(t + Vector2i(1, 0)) in [Defs.Tile.ROAD, Defs.Tile.BRIDGE] or world.tile_type(t + Vector2i(-1, 0)) in [Defs.Tile.ROAD, Defs.Tile.BRIDGE]
			var along_z := world.tile_type(t + Vector2i(0, 1)) in [Defs.Tile.ROAD, Defs.Tile.BRIDGE] or world.tile_type(t + Vector2i(0, -1)) in [Defs.Tile.ROAD, Defs.Tile.BRIDGE]
			var br := LowPolyMeshFactory.bridge_tile(along_x and not along_z)
			world.props_root.add_child(br)
			br.position = Vector3((x + 0.5) * Defs.TILE, world.deck_height, (y + 0.5) * Defs.TILE)

static func _trees(world: GameWorld, rng: RandomNumberGenerator, timber: int) -> void:
	var variants := 4
	var per: Array = []
	for v in variants:
		per.append([])
	for y in world.h:
		for x in world.w:
			var t := Vector2i(x, y)
			if world.tile_type(t) != Defs.Tile.FOREST:
				continue
			var v := rng.randi() % variants
			var c := world.tile_center(t)
			c.x += rng.randf_range(-0.35, 0.35)
			c.z += rng.randf_range(-0.35, 0.35)
			c.y = world.terrain_height(c.x, c.z) - 0.05
			var s := rng.randf_range(0.9, 1.45)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.95, 1.3), s)), c)
			per[v].append([t, xf])
			world.blocked[world.idx(t)] = 1
	var root := Node3D.new()
	root.name = "Pinewood"
	world.props_root.add_child(root)
	# Each pine variant is split into map chunks so the renderer can skip every chunk the camera cannot see
	# (one map wide MultiMesh is always drawn in full, even the pines far off screen)
	var chunked: Array = []
	for v in variants:
		var groups := {}
		for e in per[v]:
			var ck := Vector2i(e[0].x / FOREST_CHUNK, e[0].y / FOREST_CHUNK)
			if not groups.has(ck):
				groups[ck] = []
			groups[ck].append(e)
		var keys := groups.keys()
		keys.sort()
		for ck in keys:
			chunked.append([v, groups[ck]])
	for entry in chunked:
		var v: int = entry[0]
		var list: Array = entry[1]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = LowPolyMeshFactory.pine_mesh(v)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][1])
			world.trees[list[i][0]] = {"mm": mm, "i": i, "timber": timber}
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)

static func _lanterns(world: GameWorld, terrain: Dictionary, rng: RandomNumberGenerator) -> void:
	var spots: Array = []
	for l in terrain.get("lanterns", []):
		spots.append(_v2i(l))
	var spacing := int(terrain.get("road_lantern_spacing", 0))
	var max_auto := int(terrain.get("max_road_lanterns", 24))
	if spacing > 0:
		var n := 0
		for y in world.h:
			for x in world.w:
				if n >= max_auto:
					break
				var t := Vector2i(x, y)
				if world.tile_type(t) != Defs.Tile.GRASS and world.tile_type(t) != Defs.Tile.DIRT:
					continue
				if not _near_road(world, t) or world.blocked[world.idx(t)] == 1:
					continue
				var far := true
				for s in spots:
					if Vector2(s - t).length() < spacing:
						far = false
						break
				if far:
					spots.append(t)
					n += 1
	for t in spots:
		if not world.in_bounds(t):
			continue
		var lamp := LowPolyMeshFactory.streetlamp()
		world.props_root.add_child(lamp)
		var c := world.tile_center(t)
		var road_dir := Vector2.ZERO
		for nn in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var k := world.tile_type(t + nn)
			if k == Defs.Tile.ROAD or k == Defs.Tile.BRIDGE:
				road_dir += Vector2(nn)
		if road_dir.length() > 0.0:
			c.x += road_dir.normalized().x * 0.6
			c.z += road_dir.normalized().y * 0.6
			lamp.rotation.y = atan2(-road_dir.y, road_dir.x)
		c.y = world.terrain_height(c.x, c.z)
		lamp.position = c

static func _braziers(world: GameWorld, terrain: Dictionary) -> void:
	for l in terrain.get("braziers", []):
		var t := _v2i(l)
		if not world.in_bounds(t):
			continue
		var br := LowPolyMeshFactory.brazier()
		world.props_root.add_child(br)
		var c := world.tile_center(t)
		c.y = world.terrain_height(c.x, c.z)
		br.position = c
		world.set_blocked(t, true)

static func _environment(parent: Node, e: Dictionary) -> void:
	var we := WorldEnvironment.new()
	we.name = "DuskEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = SKY_SHADER
	var md: Array = e.get("moon_dir", [-0.45, 0.42, -0.78])
	var moon_dir := Vector3(float(md[0]), float(md[1]), float(md[2])).normalized()
	sm.set_shader_parameter("moon_dir", moon_dir)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = DuskPalette.AMBIENT
	env.ambient_light_energy = float(e.get("ambient_energy", 0.75)) * 1.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = float(e.get("exposure", 1.1)) * 1.2
	env.fog_enabled = true
	env.fog_light_color = DuskPalette.FOG
	env.fog_light_energy = 1.0
	env.fog_density = float(e.get("fog_density", 0.011)) * 0.75
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = float(e.get("glow", 0.9))
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	Graphics.apply_environment(env)
	we.environment = env
	parent.add_child(we)
	var moon := DirectionalLight3D.new()
	moon.name = "Moonlight"
	moon.light_color = DuskPalette.MOONLIGHT
	moon.light_energy = float(e.get("moon_energy", 0.7)) * 1.35
	moon.shadow_enabled = false
	parent.add_child(moon)
	moon.look_at_from_position(moon_dir * 50.0, Vector3.ZERO, Vector3.UP)

static func _spawn_forces(world: GameWorld, m: Dictionary) -> void:
	var pl: Dictionary = m.get("player", {})
	var r: Dictionary = pl.get("resources", {"gold": 400, "timber": 150})
	world.res[0] = {"gold": int(r.get("gold", 0)), "timber": int(r.get("timber", 0))}
	world.player_start = _v2i(pl.get("start_tile", [world.w / 2, world.h / 2]))
	for b in pl.get("buildings", []):
		world.place_building(String(b["kind"]), Defs.TEAM_PLAYER, _v2i(b["tile"]), bool(b.get("complete", true)))
	for u in pl.get("units", []):
		var t := _v2i(u["tile"])
		for i in int(u.get("count", 1)):
			var unit := world.spawn_unit(String(u["kind"]), Defs.TEAM_PLAYER, t + Vector2i(i % 3, i / 3))
			unit.tag = String(u.get("tag", ""))
	for c in m.get("captives", []):
		var t := _v2i(c["tile"])
		for i in int(c.get("count", 1)):
			var unit := world.spawn_unit(String(c.get("kind", "villager")), Defs.TEAM_PLAYER, t + Vector2i(i % 2, i / 2))
			unit.captive = true
			unit.tag = String(c.get("tag", "captive"))
			unit.status_text = "Held captive"
	var e: Dictionary = m.get("enemy", {})
	for camp in e.get("camps", []):
		var ct := _v2i(camp["tile"])
		for b in camp.get("buildings", []):
			world.place_building(String(b["kind"]), Defs.TEAM_ENEMY, _v2i(b["tile"]), true)
		for u in camp.get("units", []):
			for i in int(u.get("count", 1)):
				var off := Vector2i(rng_off(i), rng_off(i + 7))
				var unit := world.spawn_unit(String(u["kind"]), Defs.TEAM_ENEMY, ct + off)
				unit.home_tile = ct
				unit.leash = float(camp.get("leash", 16)) * Defs.TILE
				unit.status_text = "Guarding the camp"

static func rng_off(i: int) -> int:
	return [-2, 0, 2, -1, 1, 3, -3][i % 7]
