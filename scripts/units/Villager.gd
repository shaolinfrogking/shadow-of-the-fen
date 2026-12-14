class_name Villager
extends Unit
## Villager  the worker. Mines gold at Moonstone Veins, fells pine for timber,
## carries loads home to the Keep and raises new buildings.

const LOAD := 10
var carry_kind := ""
var carry_amount := 0
var res_kind := ""
var res_mine: ResourceMine = null
var res_tree := Vector2i(-1, -1)
var gstate := ""
var work_t := 0.0
var build_target: Building = null
var carry_gold: Node3D
var carry_timber: Node3D

func _ready() -> void:
	super()
	carry_gold = model.get_node_or_null("CarryGold")
	carry_timber = model.get_node_or_null("CarryTimber")

func clear_task() -> void:
	super()
	build_target = null

func command_gather_gold(m: ResourceMine) -> void:
	clear_task()
	order = "gather"
	res_kind = "gold"
	res_mine = m
	if carry_amount > 0 and carry_kind != "gold":
		_go_dropoff()
	else:
		gstate = "to_res"
		path_to_entity(m)
	status_text = "Heading to the Moonstone Vein"

func command_gather_timber(t: Vector2i) -> void:
	clear_task()
	order = "gather"
	res_kind = "timber"
	res_tree = t
	if carry_amount > 0 and carry_kind != "timber":
		_go_dropoff()
	else:
		gstate = "to_res"
		_path_to_tree()
	status_text = "Heading to the pinewood"

func command_build(b: Building) -> void:
	clear_task()
	order = "build"
	build_target = b
	path_to_entity(b)
	status_text = "Heading to build"

func command_return() -> void:
	if carry_amount <= 0:
		return
	clear_task()
	order = "gather"
	_go_dropoff()

func _path_to_tree() -> void:
	path = world.find_path(position, world.approach_tile_rect(Rect2i(res_tree, Vector2i(1, 1)), position))
	path_i = 0

func _go_dropoff() -> void:
	gstate = "to_drop"
	var d := world.nearest_dropoff(team, position)
	if d:
		path_to_entity(d)
	status_text = "Carrying %d %s home" % [carry_amount, carry_kind]

func custom_think(delta: float) -> void:
	match order:
		"gather":
			_gather(delta)
		"build":
			_build(delta)

func _gather(delta: float) -> void:
	match gstate:
		"to_res":
			if res_kind == "gold":
				if res_mine == null or not is_instance_valid(res_mine) or res_mine.amount <= 0:
					command_stop()
					return
				var arrived := step_path(delta)
				if world.dist_to_entity(position, res_mine) <= 1.6:
					gstate = "harvest"
					work_t = 0.0
					status_text = "Mining moonstone gold"
				elif arrived:
					_retry(func(): path_to_entity(res_mine))
			else:
				if not world.trees.has(res_tree):
					var from := res_tree if res_tree.x >= 0 else world.world_to_tile(position)
					res_tree = world.nearest_tree(from, 18)
					if res_tree.x < 0:
						command_stop()
						return
					_path_to_tree()
				var arrived2 := step_path(delta)
				if world.dist_to_rect(position, Rect2i(res_tree, Vector2i(1, 1))) <= 1.6:
					gstate = "harvest"
					work_t = 0.0
					status_text = "Felling pine"
				elif arrived2:
					_retry(func(): _path_to_tree())
		"harvest":
			work_t += delta
			if res_kind == "timber":
				_face(world.tile_center(res_tree))
			elif res_mine:
				_face(res_mine.center())
			if fmod(work_t, 0.7) < delta:
				swing = 1.0
			var need := 2.6 if res_kind == "gold" else 3.4
			if res_kind == "timber" and not world.trees.has(res_tree):
				gstate = "to_res"
				return
			if work_t >= need:
				var got := 0
				if res_kind == "gold":
					got = res_mine.take(LOAD) if res_mine else 0
				else:
					got = world.chop_tree(res_tree, LOAD)
				carry_kind = res_kind
				carry_amount = got
				_go_dropoff()
		"to_drop":
			var d := world.nearest_dropoff(team, position)
			if d == null:
				command_stop()
				return
			var arrived := step_path(delta)
			if world.dist_to_entity(position, d) <= 1.6:
				world.add_resource(team, carry_kind, carry_amount)
				carry_amount = 0
				carry_kind = ""
				gstate = "to_res"
				stuck = 0
				if res_kind == "gold" and res_mine:
					path_to_entity(res_mine)
					status_text = "Heading to the Moonstone Vein"
				elif res_kind == "timber":
					_path_to_tree()
					status_text = "Heading to the pinewood"
				else:
					command_stop()
			elif arrived:
				_retry(func(): path_to_entity(d))
		_:
			command_stop()

func _retry(repath: Callable) -> void:
	stuck += 1
	if stuck > 4:
		command_stop()
		status_text = "Cannot reach it"
		return
	repath.call()

func _build(delta: float) -> void:
	if build_target == null or not is_instance_valid(build_target) or not build_target.alive or build_target.complete:
		command_stop()
		return
	var arrived := step_path(delta)
	if world.dist_to_entity(position, build_target) <= 1.6:
		path = PackedVector3Array()
		path_i = 0
		_face(build_target.position)
		status_text = "Building %s" % build_target.display_name()
		build_target.construct(delta)
		if fmod(world.elapsed, 0.6) < delta:
			swing = 1.0
	elif arrived:
		_retry(func(): path_to_entity(build_target))

func _animate(delta: float) -> void:
	super(delta)
	if carry_gold:
		carry_gold.visible = carry_amount > 0 and carry_kind == "gold"
	if carry_timber:
		carry_timber.visible = carry_amount > 0 and carry_kind == "timber"

func status() -> String:
	if order == "idle":
		return "Idle" if carry_amount == 0 else "Idle carrying %d %s" % [carry_amount, carry_kind]
	return status_text
