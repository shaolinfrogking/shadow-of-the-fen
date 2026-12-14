class_name Building
extends Node3D
## A placed structure. Handles construction progress, training queues, damage and destruction.

signal died(b)
signal completed(b)

const MAX_QUEUE := 5

var world: GameWorld
var kind := ""
var team := 0
var stats: Dictionary = {}
var origin := Vector2i.ZERO
var size := 2
var hp := 1.0
var max_hp := 1.0
var armour := 0.0
var alive := true
var complete := false
var progress := 0.0
var selected := false
var queue: Array = []
var train_t := 0.0
var rally := Vector2i(-1, -1)
var model: Node3D
var scaffold: Node3D
var ring: MeshInstance3D
var lights: Array = []
var sink := 0.0

func setup(w: GameWorld, k: String, t: int, o: Vector2i, done: bool) -> void:
	world = w
	kind = k
	team = t
	origin = o
	stats = Defs.BUILDINGS[k]
	size = int(stats["size"])
	max_hp = float(stats["hp"])
	armour = float(stats.get("armour", 0.0))
	complete = done
	progress = 1.0 if done else 0.0
	hp = max_hp if done else max_hp * 0.1

func _ready() -> void:
	model = LowPolyMeshFactory.building_model(kind, team)
	add_child(model)
	for n in model.find_children("*", "OmniLight3D", true, false):
		lights.append(n)
	scaffold = LowPolyMeshFactory.scaffold(size * Defs.TILE)
	add_child(scaffold)
	ring = LowPolyMeshFactory.selection_ring(size * Defs.TILE * 0.72, team)
	ring.visible = false
	add_child(ring)
	_update_visual()
	if world:
		world.refresh_lanterns()

func display_name() -> String:
	return String(stats["name"])

func set_selected(s: bool) -> void:
	selected = s
	if ring:
		ring.visible = s

func center() -> Vector3:
	return position

func construct(delta: float) -> void:
	if complete or not alive:
		return
	var bt := float(stats["build_time"])
	progress = minf(1.0, progress + delta / bt)
	hp = minf(max_hp, hp + max_hp * 0.9 * delta / bt)
	_update_visual()
	if progress >= 1.0:
		complete = true
		_update_visual()
		world.on_building_completed(self)
		completed.emit(self)

func _update_visual() -> void:
	if model == null:
		return
	if complete:
		model.scale = Vector3.ONE
		scaffold.visible = false
	else:
		model.scale = Vector3(1.0, lerpf(0.12, 0.95, progress), 1.0)
		scaffold.visible = true
	for l in lights:
		l.visible = complete

func can_train(k: String) -> bool:
	return complete and alive and k in stats.get("trains", [])

func queue_unit(k: String) -> String:
	if not can_train(k):
		return "Cannot train that here"
	if queue.size() >= MAX_QUEUE:
		return "The queue is full"
	var d: Dictionary = Defs.UNITS[k]
	if world.supply_used(team) + int(d.get("supply", 1)) > world.supply_cap(team):
		return "Build more Homesteads to raise supply"
	if not world.spend(team, d):
		return "Not enough gold or timber"
	queue.append(k)
	return ""

func cancel_last() -> void:
	if queue.is_empty():
		return
	var k: String = queue.pop_back()
	world.refund(team, Defs.UNITS[k])
	if queue.is_empty():
		train_t = 0.0

func train_fraction() -> float:
	if queue.is_empty():
		return 0.0
	return train_t / float(Defs.UNITS[queue[0]]["train_time"])

func _process(delta: float) -> void:
	if not alive:
		sink += delta
		position.y -= delta * 0.8
		if sink > 3.0:
			queue_free()
		return
	if complete and not queue.is_empty():
		train_t += delta
		var k: String = queue[0]
		if train_t >= float(Defs.UNITS[k]["train_time"]):
			train_t = 0.0
			queue.pop_front()
			var t := world.free_tile_near_rect(Rect2i(origin, Vector2i(size, size)))
			var u := world.spawn_unit(k, team, t)
			if rally.x >= 0:
				u.command_move(rally)
			if team == Defs.TEAM_PLAYER:
				world.message.emit("%s ready" % u.display_name(), DuskPalette.UI_TEXT)
				MusicManager.play_sfx("unit_trained")

func take_damage(amount: float, attacker) -> void:
	if not alive:
		return
	hp -= maxf(1.0, amount - armour)
	world.alert_under_attack(self, attacker)
	if hp <= 0.0:
		die()

func die() -> void:
	if not alive:
		return
	alive = false
	set_selected(false)
	for l in lights:
		l.visible = false
	world.on_building_died(self)
	died.emit(self)

func status() -> String:
	if not complete:
		return "Under construction %d%%" % int(progress * 100.0)
	if not queue.is_empty():
		return "Training %s %d%%  queue %d" % [Defs.UNITS[queue[0]]["name"], int(train_fraction() * 100.0), queue.size()]
	return String(stats.get("blurb", ""))
