class_name RTSController
extends Node
## Mouse and keyboard command layer.
##   Left click or drag a box to select  right click to move, gather, build, return or attack
##   1 places a Homestead  2 places a Watchhouse  T trains from the selected building  X stops  Esc cancels

signal selection_changed

var world: GameWorld
var rig: CameraRig
var selected: Array = []
var mouse_down := false
var dragging := false
var drag_start := Vector2.ZERO
var drag_now := Vector2.ZERO
var place_kind := ""
var ghost: Node3D
var ghost_origin := Vector2i.ZERO
var ghost_ok := false
var last_error := ""
var marker: MeshInstance3D
var marker_t := 0.0

func setup(w: GameWorld, r: CameraRig) -> void:
	world = w
	rig = r
	marker = LowPolyMeshFactory.selection_ring(0.9, 0)
	marker.visible = false
	world.add_child(marker)
	world.entity_died.connect(_on_entity_died)

func _on_entity_died(e) -> void:
	if selected.has(e):
		selected.erase(e)
		selection_changed.emit()

func own_units() -> Array:
	var out: Array = []
	for s in selected:
		if s is Unit and s.alive and s.team == Defs.TEAM_PLAYER and not s.captive:
			out.append(s)
	return out

func selected_building() -> Building:
	if selected.size() == 1 and selected[0] is Building and selected[0].alive:
		return selected[0]
	return null

func select(list: Array) -> void:
	for s in selected:
		if is_instance_valid(s):
			s.set_selected(false)
	selected = []
	var own := false
	for s in list:
		if is_instance_valid(s) and s.alive:
			selected.append(s)
			s.set_selected(true)
			if s.team == Defs.TEAM_PLAYER:
				own = true
	if own:
		MusicManager.play_sfx("unit_select")
	selection_changed.emit()

func _process(delta: float) -> void:
	if marker.visible:
		marker_t -= delta
		marker.scale = Vector3.ONE * (0.6 + marker_t)
		if marker_t <= 0.0:
			marker.visible = false
	if place_kind != "" and ghost:
		_update_ghost(get_viewport().get_mouse_position())

func _unhandled_input(event: InputEvent) -> void:
	if rig.eye_mode or not rig.input_enabled:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if place_kind != "":
					try_place()
					return
				mouse_down = true
				dragging = false
				drag_start = mb.position
				drag_now = mb.position
			else:
				if mouse_down:
					if dragging:
						box_select(Rect2(drag_start, drag_now - drag_start).abs())
					else:
						click_select(mb.position)
				mouse_down = false
				dragging = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if place_kind != "":
				cancel_place()
			else:
				issue_command(mb.position)
	elif event is InputEventMouseMotion:
		if mouse_down:
			drag_now = (event as InputEventMouseMotion).position
			if drag_now.distance_to(drag_start) > 8.0:
				dragging = true
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_ESCAPE:
				cancel_place()
			KEY_1:
				begin_place("homestead")
			KEY_2:
				begin_place("watchhouse")
			KEY_T:
				train_default()
			KEY_X:
				for u in own_units():
					u.command_stop()

# ------------------------------------------------------------------ picking
func pick_entity(screen: Vector2):
	var cam := rig.cam
	var best = null
	var best_d := 28.0
	for u in world.units:
		if not u.alive or not u.visible:
			continue
		var p: Vector3 = u.position + Vector3(0, 0.7, 0)
		if cam.is_position_behind(p):
			continue
		var d := cam.unproject_position(p).distance_to(screen)
		if d < best_d:
			best_d = d
			best = u
	if best:
		return best
	# Moonstone Veins stand tall, so test the whole crystal cluster on screen and not just the ground under the cursor
	var mine_pick = _pick_mine_mesh(screen)
	if mine_pick:
		return mine_pick
	var gp = rig.ground_point(screen)
	if gp == null:
		return null
	var t := world.world_to_tile(gp)
	for b in world.buildings:
		if b.alive and b.visible and world.rect_of(b).grow(0).has_point(t):
			return b
	for m in world.mines:
		if world.rect_of(m).has_point(t):
			return m
	# Buildings are tall so also test their projected centre
	for b in world.buildings:
		if b.alive and b.visible:
			var c: Vector3 = b.position + Vector3(0, 1.5, 0)
			if not cam.is_position_behind(c) and cam.unproject_position(c).distance_to(screen) < 34.0:
				return b
	return null

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _pick_mine_mesh(screen: Vector2):
	var cam := rig.cam
	var best = null
	var best_d := INF
	for m in world.mines:
		if not m.visible:
			continue
		var c: Vector3 = m.center()
		var lo := c + Vector3(0, 0.1, 0)
		var hi := c + Vector3(0, 2.4, 0)
		if cam.is_position_behind(lo) or cam.is_position_behind(hi):
			continue
		var a := cam.unproject_position(lo)
		var b := cam.unproject_position(hi)
		var tol := maxf(26.0, a.distance_to(b) * 0.65)
		var d := _seg_dist(screen, a, b)
		if d < tol and d < best_d:
			best_d = d
			best = m
	return best

## The pine whose trunk and canopy are under the cursor, or (-1, -1). Picks by the projected tree so a
## click high on the canopy still finds it even though the ground behind belongs to another tile.
func pick_tree(screen: Vector2, around: Vector2i = Vector2i(-1, -1)) -> Vector2i:
	var cam := rig.cam
	var best := Vector2i(-1, -1)
	var best_score := INF
	var cam_pos := cam.global_position
	# A pine under the cursor always stands within a few tiles of the ground point behind it, so only test
	# those instead of every pine on the map (about 1500 on Mission 1)
	var cands: Array
	if around.x >= 0:
		cands = []
		for y in range(-PICK_TREE_R, PICK_TREE_R + 1):
			for x in range(-PICK_TREE_R, PICK_TREE_R + 1):
				var k := around + Vector2i(x, y)
				if world.trees.has(k):
					cands.append(k)
	else:
		cands = world.trees.keys()
	for t in cands:
		var base: Vector3 = world.tile_center(t)
		var lo := base + Vector3(0, 0.3, 0)
		var hi := base + Vector3(0, 3.0, 0)
		if cam.is_position_behind(lo) or cam.is_position_behind(hi):
			continue
		var a := cam.unproject_position(lo)
		var b := cam.unproject_position(hi)
		var tol := maxf(12.0, a.distance_to(b) * 0.3)
		var d := _seg_dist(screen, a, b)
		if d > tol:
			continue
		# among overlapping pines prefer the one nearest the camera, which is the one drawn on top
		var score := d / tol + base.distance_to(cam_pos) * 0.02
		if score < best_score:
			best_score = score
			best = t
	return best

const PICK_TREE_R := 7

func click_select(screen: Vector2) -> void:
	var e = pick_entity(screen)
	if e == null or e is ResourceMine:
		select([])
		return
	if e is Unit and e.captive:
		select([])
		return
	select([e])

func box_select(r: Rect2) -> void:
	var cam := rig.cam
	var list: Array = []
	for u in world.units:
		if u.alive and u.team == Defs.TEAM_PLAYER and not u.captive:
			var p: Vector3 = u.position + Vector3(0, 0.6, 0)
			if not cam.is_position_behind(p) and r.has_point(cam.unproject_position(p)):
				list.append(u)
	select(list)

# ------------------------------------------------------------------ commands
func issue_command(screen: Vector2) -> void:
	var units := own_units()
	var b := selected_building()
	var gp = rig.ground_point(screen)
	if units.is_empty():
		if b and b.team == Defs.TEAM_PLAYER and gp != null:
			b.rally = world.world_to_tile(gp)
			_show_marker(gp)
			MusicManager.play_sfx("command_confirm")
		return
	var tgt = pick_entity(screen)
	if gp == null and tgt == null:
		return
	var hostile: bool = tgt != null and (tgt is Unit or tgt is Building) and tgt.team != Defs.TEAM_PLAYER and tgt.team >= 0
	MusicManager.play_sfx("command_confirm", 0.82 if hostile else 1.0)
	var tile := world.world_to_tile(gp) if gp != null else world.world_to_tile(tgt.position)
	if tgt is Unit and tgt.team != Defs.TEAM_PLAYER and tgt.team >= 0:
		for u in units:
			u.command_attack(tgt)
		return
	if tgt is Building and tgt.team != Defs.TEAM_PLAYER:
		for u in units:
			u.command_attack(tgt)
		return
	if tgt is ResourceMine:
		for u in units:
			if u is Villager:
				u.command_gather_gold(tgt)
			else:
				u.command_move(world.approach_tile(tgt, u.position))
		_show_marker(tgt.center())
		return
	if tgt is Building and tgt.team == Defs.TEAM_PLAYER:
		for u in units:
			if u is Villager and not tgt.complete:
				u.command_build(tgt)
			elif u is Villager and tgt.stats.get("dropoff", false) and u.carry_amount > 0:
				u.command_return()
			else:
				u.command_move(world.approach_tile(tgt, u.position))
		return
	var has_villager := false
	for u in units:
		if u is Villager:
			has_villager = true
	# only Villagers fell timber, so pine picking only steers orders when one is selected
	var tree_t := pick_tree(screen, tile if gp != null else Vector2i(-1, -1)) if tgt == null and has_villager else Vector2i(-1, -1)
	if tree_t.x < 0 and has_villager and world.trees.has(tile):
		tree_t = tile
	if tree_t.x >= 0:
		tile = tree_t
		var stand := world.nearest_walkable(tile, tile)
		for u in units:
			if u is Villager:
				u.command_gather_timber(tile)
			elif stand.x >= 0:
				u.command_move(stand)
		_show_marker(world.tile_center(tile))
		return
	var offs := _formation(units.size())
	for i in units.size():
		# the first few march at once, the rest get their paths over the next frames
		units[i].command_move(tile + offs[i], i >= 4)
	if gp != null:
		_show_marker(gp)

func _formation(n: int) -> Array:
	var out: Array = [Vector2i.ZERO]
	var r := 1
	while out.size() < n:
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(y)) == r and out.size() < n:
					out.append(Vector2i(x, y))
		r += 1
	return out

func _show_marker(p: Vector3) -> void:
	marker.position = p + Vector3(0, 0.1, 0)
	marker.visible = true
	marker_t = 0.6

# ------------------------------------------------------------------ building placement
func begin_place(kind: String) -> void:
	var has_villager := false
	for u in own_units():
		if u is Villager:
			has_villager = true
	if not has_villager:
		last_error = "Select a Villager to build"
		world.message.emit(last_error, DuskPalette.UI_WARN)
		return
	if not world.can_afford(Defs.TEAM_PLAYER, Defs.BUILDINGS[kind]):
		last_error = "Not enough gold or timber"
		world.message.emit(last_error, DuskPalette.UI_WARN)
		return
	cancel_place()
	place_kind = kind
	ghost = _ghost_for(kind)
	ghost.visible = true
	_update_ghost(get_viewport().get_mouse_position())

func cancel_place() -> void:
	place_kind = ""
	if ghost:
		ghost.visible = false
		ghost = null

## Placement ghosts are built once per kind and then shown or hidden, instead of rebuilding the whole
## building mesh every time the player presses 1 or 2
var _ghost_cache: Dictionary = {}

func _ghost_for(kind: String) -> Node3D:
	if _ghost_cache.has(kind) and is_instance_valid(_ghost_cache[kind]):
		return _ghost_cache[kind]
	var g := LowPolyMeshFactory.building_model(kind, Defs.TEAM_PLAYER)
	for l in g.find_children("*", "OmniLight3D", true, false):
		l.get_parent().remove_child(l)
		l.free()
	g.set_meta("meshes", g.find_children("*", "MeshInstance3D", true, false))
	g.set_meta("ok", -1)
	g.visible = false
	world.add_child(g)
	_ghost_cache[kind] = g
	return g

func _set_ghost_ok(g: Node3D, ok: bool) -> void:
	if int(g.get_meta("ok", -1)) == int(ok):
		return
	g.set_meta("ok", int(ok))
	var gm := LowPolyMeshFactory.ghost_material(ok)
	for mi in g.get_meta("meshes", []):
		(mi as MeshInstance3D).material_override = gm

## Called while the loading cover is still up. Shows each placement ghost (in both colours) and every
## selection ring for a few frames so their shaders compile now and not on the player's first click.
func prewarm(on: bool) -> void:
	var i := 0
	for kind in ["homestead", "watchhouse"]:
		var g := _ghost_for(kind)
		if on:
			var c := world.tile_center(world.player_start + Vector2i(2 * i - 1, 2))
			g.position = c
			_set_ghost_ok(g, i == 0)
		g.visible = on
		i += 1
	for e in world.units + world.buildings:
		if is_instance_valid(e) and e.ring:
			e.ring.visible = on or e.selected
	marker.visible = on
	if on:
		marker.position = world.tile_center(world.player_start) + Vector3(0, 0.1, 0)

func _update_ghost(screen: Vector2) -> void:
	var gp = rig.ground_point(screen)
	if gp == null:
		return
	var size: int = Defs.BUILDINGS[place_kind]["size"]
	var t := world.world_to_tile(gp)
	ghost_origin = t - Vector2i(size / 2, size / 2)
	ghost_ok = world.can_place(place_kind, ghost_origin)
	var c := Vector3((ghost_origin.x + size * 0.5) * Defs.TILE, 0, (ghost_origin.y + size * 0.5) * Defs.TILE)
	c.y = world.terrain_height(c.x, c.z)
	ghost.position = c
	_set_ghost_ok(ghost, ghost_ok)

func try_place() -> bool:
	if place_kind == "":
		return false
	if not ghost_ok:
		world.message.emit("Cannot build there", DuskPalette.UI_WARN)
		return false
	return place_at(place_kind, ghost_origin)

func place_at(kind: String, origin: Vector2i) -> bool:
	if not world.can_place(kind, origin):
		return false
	if not world.spend(Defs.TEAM_PLAYER, Defs.BUILDINGS[kind]):
		world.message.emit("Not enough gold or timber", DuskPalette.UI_WARN)
		return false
	var b := world.place_building(kind, Defs.TEAM_PLAYER, origin, false)
	MusicManager.play_sfx("building_placed")
	var builders: Array = []
	for u in own_units():
		if u is Villager:
			builders.append(u)
	if builders.is_empty():
		var best = null
		var bd := INF
		for u in world.units:
			if u is Villager and u.alive and u.team == Defs.TEAM_PLAYER and not u.captive:
				var d: float = u.position.distance_to(b.position)
				if d < bd:
					bd = d
					best = u
		if best:
			builders.append(best)
	for u in builders:
		u.command_build(b)
	cancel_place()
	return true

func train_default() -> void:
	var b := selected_building()
	if b == null or b.team != Defs.TEAM_PLAYER:
		return
	var trains: Array = b.stats.get("trains", [])
	if trains.is_empty():
		return
	var err := b.queue_unit(String(trains[0]))
	if err != "":
		world.message.emit(err, DuskPalette.UI_WARN)
