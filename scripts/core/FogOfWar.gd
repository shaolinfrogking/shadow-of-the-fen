class_name FogOfWar
extends Node
## Tile based fog of war. Unexplored tiles are pitch black shroud, explored tiles stay dimly lit
## and tiles inside the sight of friendly units and buildings are fully visible.
## The result is written to a tiny R8 texture that every dusk shader samples by world position,
## with linear filtering and per tile easing so the reveal is smooth.

var world: GameWorld
var w := 64
var h := 64
var explored := PackedByteArray()
var shown := PackedFloat32Array()
var visible_now := PackedByteArray()
var bytes := PackedByteArray()
var img: Image
var tex: ImageTexture
var enabled := true
var _t := 0.0
var _offsets_cache: Dictionary = {}
## Bumped every time the shroud texture is rewritten so the minimap knows when to repaint terrain
var version := 0
var _last_sig := PackedInt32Array()
var _settling := true

func setup(wd: GameWorld) -> void:
	world = wd
	w = wd.w
	h = wd.h
	explored.resize(w * h)
	explored.fill(0)
	shown.resize(w * h)
	shown.fill(0.0)
	visible_now.resize(w * h)
	visible_now.fill(0)
	bytes.resize(w * h)
	bytes.fill(0)
	_is_active.resize(w * h)
	_is_active.fill(0)
	img = Image.create_from_data(w, h, false, Image.FORMAT_R8, bytes)
	tex = ImageTexture.create_from_image(img)
	set_enabled(enabled)

func set_enabled(on: bool) -> void:
	enabled = on
	LowPolyMeshFactory.set_fow(tex, Vector2(w * Defs.TILE, h * Defs.TILE), on)

func _offsets(r: int) -> Array:
	if _offsets_cache.has(r):
		return _offsets_cache[r]
	var out: Array = []
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if x * x + y * y <= r * r + r:
				out.append(Vector2i(x, y))
	_offsets_cache[r] = out
	return out

func reveal(t: Vector2i, r: int) -> void:
	for o in _offsets(r):
		var p: Vector2i = t + o
		if p.x >= 0 and p.y >= 0 and p.x < w and p.y < h:
			var i := p.y * w + p.x
			if visible_now[i] == 0:
				visible_now[i] = 1
				_vis_list.append(i)
			explored[i] = 1

## Tiles currently in sight, and the tiles whose shroud is still easing towards its target
var _vis_list := PackedInt32Array()
var _active := PackedInt32Array()
var _is_active := PackedByteArray()

func _activate(i: int) -> void:
	if _is_active[i] == 0:
		_is_active[i] = 1
		_active.append(i)

func _process(delta: float) -> void:
	_t += delta
	if _t < 0.1:
		return
	update_now(_t)
	_t = 0.0

func update_now(dt: float) -> void:
	# Work out what the player can see. When no friendly unit or building has changed tile or sight since
	# the last pass the whole reveal and easing pass is skipped, so a quiet settlement costs almost nothing.
	var sig := PackedInt32Array()
	for u in world.units:
		if u.alive and u.team == Defs.TEAM_PLAYER and not u.captive:
			var ut := world.world_to_tile(u.position)
			sig.append(ut.y * w + ut.x)
			sig.append(int(u.stats["sight"]))
	for b in world.buildings:
		if b.alive and b.team == Defs.TEAM_PLAYER:
			sig.append(-1 - (b.origin.y * w + b.origin.x))
			sig.append(int(b.stats["sight"]) if b.complete else 3)
	if sig != _last_sig:
		_last_sig = sig
		# Every tile that was in sight or is in sight now may need to ease, so only those go on the active list
		for i in _vis_list:
			_activate(i)
		visible_now.fill(0)
		_vis_list = PackedInt32Array()
		for u in world.units:
			if u.alive and u.team == Defs.TEAM_PLAYER and not u.captive:
				reveal(world.world_to_tile(u.position), int(u.stats["sight"]))
		for b in world.buildings:
			if b.alive and b.team == Defs.TEAM_PLAYER:
				reveal(b.origin + Vector2i(b.size / 2, b.size / 2), int(b.stats["sight"]) if b.complete else 3)
		for i in _vis_list:
			_activate(i)
	if not _active.is_empty():
		# Ease only the tiles that are still changing (a few hundred) instead of all 4096 every pass
		var k := clampf(dt * 3.5, 0.0, 1.0)
		var still := PackedInt32Array()
		for i in _active:
			var target := 0.0
			if visible_now[i] == 1:
				target = 1.0
			elif explored[i] == 1:
				target = 0.42
			var cur := shown[i]
			if absf(cur - target) > 0.01:
				cur = lerpf(cur, target, k)
				still.append(i)
			else:
				cur = target
				_is_active[i] = 0
			shown[i] = cur
			bytes[i] = int(cur * 255.0)
		_active = still
		version += 1
		img.set_data(w, h, false, Image.FORMAT_R8, bytes)
		tex.update(img)
	for u in world.units:
		if u.team != Defs.TEAM_PLAYER or u.captive:
			u.visible = (not enabled) or is_visible_tile(world.world_to_tile(u.position)) or not u.alive and u.visible
	for b in world.buildings:
		if b.team != Defs.TEAM_PLAYER:
			b.visible = (not enabled) or is_explored(b.origin + Vector2i(b.size / 2, b.size / 2))

func reveal_all() -> void:
	explored.fill(1)
	visible_now.fill(1)
	_last_sig = PackedInt32Array([-999999])
	for i in w * h:
		_activate(i)

func is_visible_tile(t: Vector2i) -> bool:
	if not enabled:
		return true
	if t.x < 0 or t.y < 0 or t.x >= w or t.y >= h:
		return false
	return visible_now[t.y * w + t.x] == 1

func is_explored(t: Vector2i) -> bool:
	if not enabled:
		return true
	if t.x < 0 or t.y < 0 or t.x >= w or t.y >= h:
		return false
	return explored[t.y * w + t.x] == 1

func shown_value(i: int) -> float:
	return shown[i] if enabled else 1.0
