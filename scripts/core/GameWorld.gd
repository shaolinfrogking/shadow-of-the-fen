class_name GameWorld
extends Node3D
## Owns the map grid, heights, pathfinding, resources and every live entity of a mission.

signal resources_changed
signal message(text: String, colour: Color)
signal unit_spawned(u)
signal entity_died(e)
signal building_finished(b)

const TILE := Defs.TILE

var w := 64
var h := 64
var tiles := PackedByteArray()
var blocked := PackedByteArray()
var heights := PackedFloat32Array()
var deck_height := 0.25
var water_level := -0.55
var astar := AStarGrid2D.new()
var trees: Dictionary = {}
var mines: Array = []
var units: Array = []
var buildings: Array = []
var res: Array = [{"gold": 0, "timber": 0}, {"gold": 0, "timber": 0}]
var kills: Dictionary = {}
var losses: Dictionary = {}
var fog: FogOfWar
var mission: Dictionary = {}
var elapsed := 0.0
var units_root: Node3D
var buildings_root: Node3D
var props_root: Node3D
var player_start := Vector2i(20, 32)
var _lanterns: Array = []
var _attack_msg_cd := 0.0

func _init() -> void:
	name = "World"
	units_root = Node3D.new()
	units_root.name = "Units"
	buildings_root = Node3D.new()
	buildings_root.name = "Buildings"
	props_root = Node3D.new()
	props_root.name = "Props"
	add_child(props_root)
	add_child(buildings_root)
	add_child(units_root)

func setup_grid(mw: int, mh: int) -> void:
	w = mw
	h = mh
	tiles.resize(w * h)
	tiles.fill(Defs.Tile.GRASS)
	blocked.resize(w * h)
	blocked.fill(0)
	heights.resize((w + 1) * (h + 1))
	heights.fill(0.0)

# ---------------------------------------------------------------- grid helpers
func idx(t: Vector2i) -> int:
	return t.y * w + t.x

func in_bounds(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < w and t.y < h

func tile_type(t: Vector2i) -> int:
	return tiles[idx(t)] if in_bounds(t) else Defs.Tile.WATER

func set_tile(t: Vector2i, v: int) -> void:
	if in_bounds(t):
		tiles[idx(t)] = v

func world_size() -> Vector2:
	return Vector2(w * TILE, h * TILE)

func corner_h(cx: int, cz: int) -> float:
	cx = clampi(cx, 0, w)
	cz = clampi(cz, 0, h)
	return heights[cz * (w + 1) + cx]

func set_corner_h(cx: int, cz: int, v: float) -> void:
	if cx >= 0 and cz >= 0 and cx <= w and cz <= h:
		heights[cz * (w + 1) + cx] = v
		_top_h = -INF

func terrain_height(x: float, z: float) -> float:
	var fx := clampf(x / TILE, 0.0, float(w) - 0.001)
	var fz := clampf(z / TILE, 0.0, float(h) - 0.001)
	var x0 := int(floor(fx))
	var z0 := int(floor(fz))
	var tx := fx - x0
	var tz := fz - z0
	var a := corner_h(x0, z0)
	var b := corner_h(x0 + 1, z0)
	var c := corner_h(x0, z0 + 1)
	var d := corner_h(x0 + 1, z0 + 1)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)

func height_at(x: float, z: float) -> float:
	var t := Vector2i(int(floor(x / TILE)), int(floor(z / TILE)))
	if in_bounds(t) and tiles[idx(t)] == Defs.Tile.BRIDGE:
		return deck_height
	return terrain_height(x, z)

func world_to_tile(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / TILE)), int(floor(p.z / TILE)))

func tile_center(t: Vector2i) -> Vector3:
	var x := (t.x + 0.5) * TILE
	var z := (t.y + 0.5) * TILE
	return Vector3(x, height_at(x, z), z)

func is_walkable(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var i := idx(t)
	return blocked[i] == 0 and tiles[i] != Defs.Tile.WATER

func rebuild_astar() -> void:
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for y in h:
		for x in w:
			var t := Vector2i(x, y)
			astar.set_point_solid(t, not is_walkable(t))

func set_blocked(t: Vector2i, b: bool) -> void:
	if not in_bounds(t):
		return
	blocked[idx(t)] = 1 if b else 0
	if astar.region.size.x > 0:
		astar.set_point_solid(t, not is_walkable(t))

func nearest_walkable(t: Vector2i, from: Vector2i, max_r: int = 10) -> Vector2i:
	if is_walkable(t):
		return t
	for r in range(1, max_r + 1):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if absi(x) != r and absi(y) != r:
					continue
				var p := t + Vector2i(x, y)
				if is_walkable(p):
					var d := Vector2(p - from).length()
					if d < best_d:
						best_d = d
						best = p
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)

func find_path(from_pos: Vector3, goal: Vector2i) -> PackedVector3Array:
	var out := PackedVector3Array()
	var s := world_to_tile(from_pos)
	if not is_walkable(s):
		s = nearest_walkable(s, s, 4)
	if s.x < 0:
		return out
	var g := goal if is_walkable(goal) else nearest_walkable(goal, s)
	if g.x < 0:
		return out
	if s == g:
		out.append(tile_center(g))
		return out
	var ids := astar.get_id_path(s, g)
	if ids.size() == 0:
		return out
	for i in range(1, ids.size()):
		out.append(tile_center(ids[i]))
	return out

# ------------------------------------------------------------------ entity queries
func rect_of(e) -> Rect2i:
	if e is Building or e is ResourceMine:
		return Rect2i(e.origin, Vector2i(e.size, e.size))
	return Rect2i(world_to_tile(e.position), Vector2i(1, 1))

func dist_to_rect(p: Vector3, r: Rect2i) -> float:
	var minx := r.position.x * TILE
	var minz := r.position.y * TILE
	var maxx := (r.position.x + r.size.x) * TILE
	var maxz := (r.position.y + r.size.y) * TILE
	var cx := clampf(p.x, minx, maxx)
	var cz := clampf(p.z, minz, maxz)
	return Vector2(p.x - cx, p.z - cz).length()

func dist_to_entity(p: Vector3, e) -> float:
	if e is Unit:
		return maxf(0.0, Vector2(p.x - e.position.x, p.z - e.position.z).length() - 0.45)
	return dist_to_rect(p, rect_of(e))

func approach_tile_rect(r: Rect2i, from: Vector3) -> Vector2i:
	var ft := world_to_tile(from)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in range(r.position.y - 1, r.position.y + r.size.y + 1):
		for x in range(r.position.x - 1, r.position.x + r.size.x + 1):
			var p := Vector2i(x, y)
			if r.has_point(p) or not is_walkable(p):
				continue
			var d := Vector2(p - ft).length()
			if d < best_d:
				best_d = d
				best = p
	if best.x < 0:
		best = nearest_walkable(r.position, ft)
	return best

func approach_tile(e, from: Vector3) -> Vector2i:
	if e is Unit:
		return world_to_tile(e.position)
	return approach_tile_rect(rect_of(e), from)

func find_enemy_near(p: Vector3, team: int, radius: float, include_buildings: bool = true) -> Node3D:
	var best: Node3D = null
	var best_d := radius
	for u in units:
		if u.alive and u.team != team and not u.captive and u.team >= 0:
			var d := Vector2(u.position.x - p.x, u.position.z - p.z).length()
			if d < best_d:
				best_d = d
				best = u
	if best == null and include_buildings:
		best_d = radius
		for b in buildings:
			if b.alive and b.team != team:
				var d := dist_to_rect(p, rect_of(b))
				if d < best_d:
					best_d = d
					best = b
	return best

func nearest_dropoff(team: int, p: Vector3) -> Building:
	var best: Building = null
	var best_d := INF
	for b in buildings:
		if b.alive and b.team == team and b.complete and b.stats.get("dropoff", false):
			var d := dist_to_rect(p, rect_of(b))
			if d < best_d:
				best_d = d
				best = b
	return best

func nearest_tree(t: Vector2i, max_r: int = 16) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for k in trees.keys():
		var d := Vector2(k - t).length()
		if d < best_d and d <= max_r:
			var reachable := false
			for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if is_walkable(k + n):
					reachable = true
					break
			if reachable:
				best_d = d
				best = k
	return best

func chop_tree(t: Vector2i, n: int) -> int:
	if not trees.has(t):
		return 0
	var tr: Dictionary = trees[t]
	var got := mini(n, int(tr["timber"]))
	if got > 0:
		MusicManager.play_sfx("wood_chop")
	tr["timber"] = int(tr["timber"]) - got
	if int(tr["timber"]) <= 0:
		remove_tree(t)
	return got

func remove_tree(t: Vector2i) -> void:
	if not trees.has(t):
		return
	var tr: Dictionary = trees[t]
	var mm: MultiMesh = tr["mm"]
	var i: int = tr["i"]
	var xf := mm.get_instance_transform(i)
	mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), xf.origin))
	trees.erase(t)
	set_blocked(t, false)
	if tr.has("stump"):
		pass

func count_buildings(kind: String, team: int, completed_only: bool = true) -> int:
	var n := 0
	for b in buildings:
		if b.alive and b.team == team and (kind == "any" or b.kind == kind) and (b.complete or not completed_only):
			n += 1
	return n

func count_units(kind: String, team: int) -> int:
	var n := 0
	for u in units:
		if u.alive and u.team == team and not u.captive and (kind == "any" or u.kind == kind):
			n += 1
	return n

func supply_cap(team: int) -> int:
	var cap := 0
	for b in buildings:
		if b.alive and b.team == team and b.complete:
			cap += int(b.stats.get("supply", 0))
	return cap

func supply_used(team: int) -> int:
	var used := 0
	for u in units:
		if u.alive and u.team == team and not u.captive:
			used += int(u.stats.get("supply", 1))
	for b in buildings:
		if b.alive and b.team == team:
			for k in b.queue:
				used += int(Defs.UNITS[k].get("supply", 1))
	return used

# ------------------------------------------------------------------ economy
func can_afford(team: int, d: Dictionary) -> bool:
	return res[team]["gold"] >= int(d.get("cost_gold", 0)) and res[team]["timber"] >= int(d.get("cost_timber", 0))

func spend(team: int, d: Dictionary) -> bool:
	if not can_afford(team, d):
		return false
	res[team]["gold"] -= int(d.get("cost_gold", 0))
	res[team]["timber"] -= int(d.get("cost_timber", 0))
	resources_changed.emit()
	return true

func refund(team: int, d: Dictionary) -> void:
	res[team]["gold"] += int(d.get("cost_gold", 0))
	res[team]["timber"] += int(d.get("cost_timber", 0))
	resources_changed.emit()

func add_resource(team: int, kind: String, amount: int) -> void:
	if amount <= 0 or kind == "":
		return
	res[team][kind] = int(res[team][kind]) + amount
	if team == Defs.TEAM_PLAYER and kind == "gold":
		MusicManager.play_sfx("gold_mined")
	resources_changed.emit()

# ------------------------------------------------------------------ spawning
func free_tile_near_rect(r: Rect2i) -> Vector2i:
	for ring in range(1, 8):
		for y in range(r.position.y - ring, r.position.y + r.size.y + ring):
			for x in range(r.position.x - ring, r.position.x + r.size.x + ring):
				var p := Vector2i(x, y)
				if r.has_point(p) or not is_walkable(p):
					continue
				var busy := false
				for u in units:
					if u.alive and world_to_tile(u.position) == p:
						busy = true
						break
				if not busy:
					return p
	return nearest_walkable(r.position + Vector2i(r.size.x, r.size.y), r.position)

func spawn_unit(kind: String, team: int, t: Vector2i) -> Unit:
	var u: Unit
	match kind:
		"villager":
			u = Villager.new()
		"raider", "mire_brute":
			u = MirekinRaider.new()
		_:
			u = Warden.new()
	u.setup(self, kind, team)
	var p := t if is_walkable(t) else nearest_walkable(t, t)
	if p.x < 0:
		p = t
	units_root.add_child(u)
	u.position = tile_center(p) + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	u.position.y = height_at(u.position.x, u.position.z)
	units.append(u)
	unit_spawned.emit(u)
	return u

func can_place(kind: String, origin: Vector2i, check_fog: bool = true) -> bool:
	var size: int = Defs.BUILDINGS[kind]["size"]
	for y in size:
		for x in size:
			var t := origin + Vector2i(x, y)
			if not is_walkable(t):
				return false
			var tt := tiles[idx(t)]
			if tt == Defs.Tile.BRIDGE or tt == Defs.Tile.WATER:
				return false
			if check_fog and fog and not fog.is_explored(t):
				return false
	for u in units:
		if u.alive and u.team != Defs.TEAM_PLAYER and Rect2i(origin, Vector2i(size, size)).has_point(world_to_tile(u.position)):
			return false
	return true

func place_building(kind: String, team: int, origin: Vector2i, complete: bool) -> Building:
	var b := Building.new()
	b.setup(self, kind, team, origin, complete)
	var size: int = b.size
	var avg := 0.0
	for y in size + 1:
		for x in size + 1:
			avg += corner_h(origin.x + x, origin.y + y)
	avg /= float((size + 1) * (size + 1))
	buildings_root.add_child(b)
	b.position = Vector3((origin.x + size * 0.5) * TILE, avg, (origin.y + size * 0.5) * TILE)
	for y in size:
		for x in size:
			set_blocked(origin + Vector2i(x, y), true)
	buildings.append(b)
	for u in units:
		if u.alive and Rect2i(origin, Vector2i(size, size)).has_point(world_to_tile(u.position)):
			var free := free_tile_near_rect(Rect2i(origin, Vector2i(size, size)))
			u.position = tile_center(free)
	return b

# ------------------------------------------------------------------ events
func on_unit_died(u: Unit) -> void:
	units.erase(u)
	if u.team == Defs.TEAM_ENEMY:
		kills[u.kind] = int(kills.get(u.kind, 0)) + 1
		kills["any"] = int(kills.get("any", 0)) + 1
	else:
		losses[u.kind] = int(losses.get(u.kind, 0)) + 1
	entity_died.emit(u)

func on_building_died(b: Building) -> void:
	for y in b.size:
		for x in b.size:
			set_blocked(b.origin + Vector2i(x, y), false)
	buildings.erase(b)
	if b.team == Defs.TEAM_PLAYER:
		message.emit("%s has fallen" % b.display_name(), DuskPalette.UI_WARN)
	else:
		kills["building"] = int(kills.get("building", 0)) + 1
		message.emit("%s destroyed" % b.display_name(), DuskPalette.UI_GOOD)
	entity_died.emit(b)

func on_building_completed(b: Building) -> void:
	if b.team == Defs.TEAM_PLAYER:
		message.emit("%s complete" % b.display_name(), DuskPalette.UI_GOOD)
		MusicManager.play_sfx("building_complete")
	building_finished.emit(b)

func alert_under_attack(victim, attacker) -> void:
	if victim.team != Defs.TEAM_PLAYER or attacker == null or not is_instance_valid(attacker):
		return
	if _attack_msg_cd <= 0.0:
		_attack_msg_cd = 12.0
		message.emit("The settlement is under attack", DuskPalette.UI_WARN)
		MusicManager.play_sfx("raid_horn")
	MusicManager.notify_combat()
	for u in units:
		if u.alive and u.team == Defs.TEAM_PLAYER and u.stats.get("aggro", false) and u.order == "idle":
			if u.position.distance_to(victim.position) < 22.0:
				u.engage(attacker)

## Group move path requests, served a few per frame so a big selection never stalls one frame
var _path_queue: Array = []
var _top_h := -INF

func queue_path(u, t: Vector2i) -> void:
	_path_queue.append([u, t])

func _pump_paths() -> void:
	var t0 := Time.get_ticks_usec()
	var n := 0
	while not _path_queue.is_empty() and (n < 3 or Time.get_ticks_usec() - t0 < 1500):
		var e: Array = _path_queue.pop_front()
		var u = e[0]
		if is_instance_valid(u) and u.alive and u.path_pending and u.goal_tile == e[1]:
			u.path = find_path(u.position, e[1])
			u.path_i = 0
			u.path_pending = false
			n += 1

## Highest terrain corner, so screen to ground picking can skip the empty air above the map
func top_height() -> float:
	if _top_h == -INF:
		_top_h = deck_height
		for v in heights:
			_top_h = maxf(_top_h, v)
	return _top_h

func _process(delta: float) -> void:
	elapsed += delta
	if not _path_queue.is_empty():
		_pump_paths()
	_attack_msg_cd -= delta
	_separate()
	if _lanterns.is_empty() and is_inside_tree():
		_lanterns = get_tree().get_nodes_in_group("dusk_lanterns")
	# The lantern flicker is slow (a few hertz) so 30 updates a second looks identical and halves the light uploads
	_flicker_t += delta
	if _flicker_t < 0.033:
		return
	_flicker_t = 0.0
	var i := 0
	for l in _lanterns:
		if is_instance_valid(l):
			if l.visible and l.light_cull_mask != 0:
				var base: float = l.get_meta("base_energy", 1.5)
				l.light_energy = base * (0.88 + 0.08 * sin(elapsed * 7.3 + i * 1.7) + 0.04 * sin(elapsed * 23.0 + i * 3.1))
		i += 1

func refresh_lanterns() -> void:
	_lanterns.clear()

var _flicker_t := 0.0
var _sep_grid: Dictionary = {}

## Pushes overlapping units apart. Units are bucketed into a grid as wide as the push radius so each
## unit only meets its immediate neighbours instead of every other unit on the map.
func _separate() -> void:
	var n := units.size()
	if n < 2:
		return
	_sep_grid.clear()
	for a in n:
		var ua: Unit = units[a]
		if not ua.alive:
			continue
		var key := int(floorf(ua.position.x / 0.7) + 512.0) * 4096 + int(floorf(ua.position.z / 0.7) + 512.0)
		if _sep_grid.has(key):
			_sep_grid[key].append(a)
		else:
			_sep_grid[key] = [a]
	for a in n:
		var ua: Unit = units[a]
		if not ua.alive:
			continue
		var cx := int(floorf(ua.position.x / 0.7) + 512.0)
		var cz := int(floorf(ua.position.z / 0.7) + 512.0)
		for gx in range(cx - 1, cx + 2):
			for gz in range(cz - 1, cz + 2):
				var cell = _sep_grid.get(gx * 4096 + gz)
				if cell == null:
					continue
				for b in cell:
					if b <= a:
						continue
					var ub: Unit = units[b]
					var dx := ub.position.x - ua.position.x
					var dz := ub.position.z - ua.position.z
					var d2 := dx * dx + dz * dz
					if d2 < 0.49 and d2 > 0.0001:
						var d := sqrt(d2)
						var push := (0.7 - d) * 0.25
						var nx := dx / d * push
						var nz := dz / d * push
						_nudge(ua, -nx, -nz)
						_nudge(ub, nx, nz)

func _nudge(u: Unit, dx: float, dz: float) -> void:
	var np := u.position + Vector3(dx, 0, dz)
	if is_walkable(world_to_tile(np)):
		u.position.x = np.x
		u.position.z = np.z
