class_name Unit
extends Node3D
## Base class for every Shadow of the Fen unit. Handles movement along A star paths, combat,
## damage, death and simple procedural animation (walk bob, weapon swing, hurt flash).

signal died(unit)

var world: GameWorld
var kind := ""
var team := 0
var stats: Dictionary = {}
var hp := 1.0
var max_hp := 1.0
var armour := 0.0
var alive := true
var selected := false
var captive := false
var tag := ""
var order := "idle"
var status_text := "Idle"
var path := PackedVector3Array()
var path_i := 0
var target = null
var goal_tile := Vector2i(-1, -1)
var attack_move_goal := Vector2i(-1, -1)
var home_tile := Vector2i(-1, -1)
var leash := 0.0
var attack_cd := 0.0
var repath_cd := 0.0
var scan_cd := 0.0
var anim_t := 0.0
var swing := 0.0
var hurt := 0.0
var moving := false
var facing := 0.0
var dying := 0.0
var stuck := 0
var model: Node3D
var body_node: Node3D
var leg_l: Node3D
var leg_r: Node3D
var weapon_pivot: Node3D
var ring: MeshInstance3D
var walk_blend := 0.0
var idle_t := 0.0
## True while a group move waits its turn in GameWorld's path queue (big selections are pathed a few per frame)
var path_pending := false

func setup(w: GameWorld, k: String, t: int) -> void:
	world = w
	kind = k
	team = t
	stats = Defs.UNITS[k]
	max_hp = float(stats["hp"])
	hp = max_hp
	armour = float(stats.get("armour", 0.0))
	facing = randf() * TAU

func _ready() -> void:
	model = LowPolyMeshFactory.unit_model(kind, team)
	add_child(model)
	body_node = model.get_node_or_null("Body")
	leg_l = model.get_node_or_null("LegL")
	leg_r = model.get_node_or_null("LegR")
	weapon_pivot = model.get_node_or_null("WeaponPivot")
	anim_t = randf() * TAU
	idle_t = randf() * TAU
	add_child(LowPolyMeshFactory.team_marker(0.5 if kind != "mire_brute" else 0.7, team))
	ring = LowPolyMeshFactory.selection_ring(0.6, team)
	ring.visible = false
	add_child(ring)

func display_name() -> String:
	return String(stats["name"])

func set_selected(s: bool) -> void:
	selected = s
	if ring:
		ring.visible = s

# ------------------------------------------------------------------ commands
func clear_task() -> void:
	target = null
	attack_move_goal = Vector2i(-1, -1)
	path = PackedVector3Array()
	path_i = 0
	stuck = 0
	path_pending = false

func command_move(t: Vector2i, deferred: bool = false) -> void:
	clear_task()
	order = "move"
	goal_tile = t
	status_text = "Marching"
	if deferred and world:
		path_pending = true
		world.queue_path(self, t)
	else:
		path_to_tile(t)

func command_attack(e) -> void:
	clear_task()
	engage(e)

func command_attack_move(t: Vector2i) -> void:
	clear_task()
	order = "attack_move"
	attack_move_goal = t
	status_text = "On the hunt"
	path_to_tile(t)

func command_stop() -> void:
	clear_task()
	order = "idle"
	status_text = "Idle"

func engage(e) -> void:
	if e == null or not is_instance_valid(e):
		return
	target = e
	order = "attack"
	status_text = "Fighting"
	repath_cd = 0.0

func path_to_tile(t: Vector2i) -> void:
	path_pending = false
	path = world.find_path(position, t)
	path_i = 0

func path_to_entity(e) -> void:
	var a := world.approach_tile(e, position)
	path_pending = false
	path = world.find_path(position, a)
	path_i = 0

# ------------------------------------------------------------------ simulation
func _process(delta: float) -> void:
	if not alive:
		_death_anim(delta)
		return
	moving = false
	think(delta)
	_animate(delta)

func think(delta: float) -> void:
	match order:
		"idle":
			_idle(delta)
		"move":
			if step_path(delta):
				order = "idle"
				status_text = "Idle"
		"attack":
			_attack(delta)
		"attack_move":
			_attack_move(delta)
		_:
			custom_think(delta)

func custom_think(_delta: float) -> void:
	pass

func can_fight() -> bool:
	return float(stats.get("damage", 0.0)) > 0.0

func _idle(delta: float) -> void:
	if not stats.get("aggro", false):
		return
	scan_cd -= delta
	if scan_cd > 0.0:
		return
	scan_cd = 0.45 + randf() * 0.2
	var e := world.find_enemy_near(position, team, float(stats["sight"]) * Defs.TILE * 0.8)
	if e:
		engage(e)

func _attack_move(delta: float) -> void:
	scan_cd -= delta
	if scan_cd <= 0.0:
		scan_cd = 0.4
		var e := world.find_enemy_near(position, team, float(stats["sight"]) * Defs.TILE * 0.8)
		if e:
			target = e
			order = "attack"
			status_text = "Fighting"
			return
	if step_path(delta):
		order = "idle"
		status_text = "Idle"

func _target_valid() -> bool:
	return target != null and is_instance_valid(target) and target.alive

func _attack(delta: float) -> void:
	if not _target_valid():
		target = null
		if attack_move_goal.x >= 0:
			order = "attack_move"
			path_to_tile(attack_move_goal)
		else:
			order = "idle"
			status_text = "Idle"
		return
	var d := world.dist_to_entity(position, target)
	if d <= float(stats["range"]):
		_face(target.position)
		attack_cd -= delta
		if attack_cd <= 0.0:
			attack_cd = float(stats["cooldown"])
			swing = 1.0
			if team == Defs.TEAM_PLAYER or target.team == Defs.TEAM_PLAYER:
				MusicManager.notify_combat()
				if visible:
					MusicManager.play_sfx("sword_hit")
			target.take_damage(float(stats["damage"]), self)
	else:
		if home_tile.x >= 0 and leash > 0.0 and position.distance_to(world.tile_center(home_tile)) > leash:
			target = null
			command_move(home_tile)
			return
		repath_cd -= delta
		if repath_cd <= 0.0 or path_i >= path.size():
			repath_cd = 0.6
			path_to_entity(target)
		step_path(delta)

func step_path(delta: float) -> bool:
	if path_pending:
		return false
	if path_i >= path.size():
		return true
	var wp := path[path_i]
	var to := Vector3(wp.x - position.x, 0, wp.z - position.z)
	var d := to.length()
	var step := float(stats["speed"]) * delta
	moving = true
	if d <= step:
		position.x = wp.x
		position.z = wp.z
		path_i += 1
	else:
		position += to / d * step
		facing = atan2(to.x, to.z)
	var target_y := world.height_at(position.x, position.z)
	position.y = lerpf(position.y, target_y, 1.0 - exp(-delta * 16.0))
	return path_i >= path.size()

func _face(p: Vector3) -> void:
	var to := p - position
	if Vector2(to.x, to.z).length() > 0.01:
		facing = atan2(to.x, to.z)

func take_damage(amount: float, attacker) -> void:
	if not alive:
		return
	hp -= maxf(1.0, amount - armour)
	hurt = 0.25
	world.alert_under_attack(self, attacker)
	if hp <= 0.0:
		die()
		return
	if attacker and is_instance_valid(attacker) and attacker.alive and can_fight():
		if order == "idle" or order == "attack_move" or (order == "attack" and not _target_valid()):
			if stats.get("aggro", false):
				engage(attacker)

func die() -> void:
	if not alive:
		return
	alive = false
	hp = 0.0
	set_selected(false)
	dying = 0.0
	world.on_unit_died(self)
	died.emit(self)

func _death_anim(delta: float) -> void:
	dying += delta
	if model:
		model.rotation.x = minf(dying * 4.0, PI * 0.5)
		if dying > 1.2:
			model.position.y -= delta * 0.6
	if dying > 3.0:
		queue_free()

func _animate(delta: float) -> void:
	if model == null:
		return
	var blend_rate := 1.0 - exp(-delta * 10.0)
	walk_blend = lerpf(walk_blend, 1.0 if moving else 0.0, blend_rate)
	if walk_blend > 0.005:
		var spd := maxf(2.0, float(stats.get("speed", 4.0)))
		anim_t += delta * (2.6 * spd)
	idle_t += delta
	var stride := sin(anim_t)
	model.position.y = absf(stride) * 0.06 * walk_blend
	model.rotation.x = 0.08 * walk_blend
	model.rotation.z = stride * 0.045 * walk_blend
	if body_node:
		body_node.rotation.y = stride * 0.08 * walk_blend
	if leg_l and leg_r:
		var leg_ang := stride * 0.55 * walk_blend
		leg_l.rotation.x = leg_ang
		leg_r.rotation.x = -leg_ang
	model.rotation.y = lerp_angle(model.rotation.y, facing, 1.0 - exp(-delta * 12.0))
	swing = maxf(0.0, swing - delta * 3.0)
	if weapon_pivot:
		if swing > 0.001:
			weapon_pivot.rotation.x = -sin(swing * PI) * 1.7
		else:
			weapon_pivot.rotation.x = -stride * 0.22 * walk_blend
	hurt = maxf(0.0, hurt - delta)
	var s := 1.0 + hurt * 0.4
	var breath := 1.0 + sin(idle_t * 2.2) * 0.014 * (1.0 - walk_blend)
	model.scale = Vector3(s, breath, s) * (1.4 if kind == "mire_brute" else 1.0)

func status() -> String:
	return status_text
