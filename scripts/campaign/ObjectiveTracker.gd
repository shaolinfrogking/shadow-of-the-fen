class_name ObjectiveTracker
extends Node
## Evaluates the objectives of the loaded mission twice a second and raises victory or defeat.
## Supported objective types  build  kill  destroy_all  destroy_building  survive  rescue  escort  reach
## Objectives marked required must all be met for victory. An objective with victory_alone wins on its own.

signal changed
signal victory
signal defeat(reason: String)

var world: GameWorld
var objectives: Array = []
var defeat_rules: Dictionary = {}
var finished := false
var outcome := ""
var _t := 0.0

const SUPPORTED := ["build", "kill", "destroy_all", "destroy_building", "survive", "rescue", "escort", "reach"]

func setup(w: GameWorld, m: Dictionary) -> void:
	world = w
	defeat_rules = m.get("defeat", {})
	for o in m.get("objectives", []):
		var d: Dictionary = o.duplicate(true)
		d["done"] = false
		d["progress"] = 0
		d["required"] = d.get("required", true)
		d["count"] = int(d.get("count", 1))
		objectives.append(d)
	evaluate()

func _process(delta: float) -> void:
	if finished:
		return
	_t += delta
	if _t < 0.5:
		return
	_t = 0.0
	evaluate()

func evaluate() -> void:
	var any_change := false
	for o in objectives:
		var before: int = o["progress"]
		var was: bool = o["done"]
		var p := 0
		match String(o["type"]):
			"build":
				p = world.count_buildings(String(o["kind"]), Defs.TEAM_PLAYER, true)
			"kill":
				p = int(world.kills.get(String(o.get("kind", "any")), 0))
			"destroy_all":
				var left := world.count_buildings("any", Defs.TEAM_ENEMY, false)
				if o.get("include_units", false):
					left += world.count_units("any", Defs.TEAM_ENEMY)
				p = 1 if left == 0 else 0
			"destroy_building":
				p = int(o["count"]) - world.count_buildings(String(o["kind"]), Defs.TEAM_ENEMY, false)
			"survive":
				p = int(world.elapsed)
			"rescue":
				_free_captives()
				p = 0
				for u in world.units:
					if u.alive and u.tag == String(o.get("tag", "captive")) and not u.captive:
						p += 1
			"escort", "reach":
				p = 0
				var area: Array = o.get("area", [0, 0, 1, 1])
				var r := Rect2i(int(area[0]), int(area[1]), int(area[2]), int(area[3]))
				for u in world.units:
					if u.alive and u.team == Defs.TEAM_PLAYER and not u.captive and r.has_point(world.world_to_tile(u.position)):
						if o.get("tag", "") == "" or u.tag == String(o["tag"]):
							p += 1
			_:
				p = 0
		o["progress"] = mini(p, int(o["count"]))
		if not was and o["progress"] >= int(o["count"]):
			o["done"] = true
			world.message.emit("Objective complete  %s" % String(o["text"]), DuskPalette.UI_GOOD)
		if before != o["progress"] or was != o["done"]:
			any_change = true
	if any_change:
		changed.emit()
	_check_end()

func _free_captives() -> void:
	for u in world.units:
		if u.alive and u.captive:
			for p in world.units:
				if p.alive and p.team == Defs.TEAM_PLAYER and not p.captive and p.position.distance_to(u.position) < 3.0 * Defs.TILE:
					u.captive = false
					world.message.emit("%s freed" % u.display_name(), DuskPalette.UI_GOOD)
					break

func _check_end() -> void:
	if finished:
		return
	var all_req := true
	var any_req := false
	for o in objectives:
		if o["required"]:
			any_req = true
			if not o["done"]:
				all_req = false
		if o.get("victory_alone", false) and o["done"]:
			_win()
			return
	if any_req and all_req:
		_win()
		return
	var lose_kind := String(defeat_rules.get("lose_building", "keep"))
	if lose_kind != "" and world.count_buildings(lose_kind, Defs.TEAM_PLAYER, false) == 0:
		_lose("%s has fallen" % Defs.BUILDINGS.get(lose_kind, {"name": "Your stronghold"})["name"])
		return
	if world.count_units("any", Defs.TEAM_PLAYER) == 0 and world.count_buildings("any", Defs.TEAM_PLAYER, false) == 0:
		_lose("Every Warden has fallen")
		return
	var escort_tag := String(defeat_rules.get("lose_unit_tag", ""))
	if escort_tag != "":
		var found := false
		for u in world.units:
			if u.alive and u.tag == escort_tag:
				found = true
		if not found:
			_lose("The Lantern Bearer has fallen")

func _win() -> void:
	finished = true
	outcome = "victory"
	victory.emit()

func _lose(reason: String) -> void:
	finished = true
	outcome = "defeat"
	defeat.emit(reason)
