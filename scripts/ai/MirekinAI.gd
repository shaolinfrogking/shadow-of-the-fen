class_name MirekinAI
extends Node
## Mirekin Horde behaviour. Camp guards prowl and defend their camp on a leash
## while scheduled raiding parties march on the player settlement at set times.

var world: GameWorld
var camps: Array = []
var raids: Array = []
var next_raid := 0
var raid_units: Array = []

func setup(w: GameWorld, m: Dictionary) -> void:
	world = w
	var e: Dictionary = m.get("enemy", {})
	camps = e.get("camps", [])
	raids = e.get("raids", []).duplicate()
	raids.sort_custom(func(a, b): return float(a["time"]) < float(b["time"]))

func time_to_next_raid() -> float:
	if next_raid >= raids.size():
		return -1.0
	return maxf(0.0, float(raids[next_raid]["time"]) - world.elapsed)

func _process(_delta: float) -> void:
	if next_raid < raids.size() and world.elapsed >= float(raids[next_raid]["time"]):
		launch(raids[next_raid])
		next_raid += 1

func launch(r: Dictionary) -> void:
	var ci := int(r.get("camp", 0))
	var origin := Vector2i(10, 10)
	if ci < camps.size():
		var ct: Array = camps[ci]["tile"]
		origin = Vector2i(int(ct[0]), int(ct[1]))
	if r.has("from"):
		origin = Vector2i(int(r["from"][0]), int(r["from"][1]))
	var goal := _player_target()
	for spec in r.get("units", []):
		for i in int(spec.get("count", 1)):
			var u := world.spawn_unit(String(spec["kind"]), Defs.TEAM_ENEMY, origin + Vector2i(i % 3, i / 3))
			u.command_attack_move(goal)
			raid_units.append(u)
	world.message.emit(String(r.get("message", "A Mirekin raiding party is coming")), DuskPalette.UI_WARN)

func _player_target() -> Vector2i:
	for b in world.buildings:
		if b.alive and b.team == Defs.TEAM_PLAYER and b.kind == "keep":
			return b.origin + Vector2i(1, b.size + 1)
	for b in world.buildings:
		if b.alive and b.team == Defs.TEAM_PLAYER:
			return b.origin
	return world.player_start
