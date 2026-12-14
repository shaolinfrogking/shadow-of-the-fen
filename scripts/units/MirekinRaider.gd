class_name MirekinRaider
extends Unit
## Mirekin Raider  bog born enemy with glowing neon green eyes. Guards camps, patrols and raids.

var patrol_cd := 0.0

func custom_think(delta: float) -> void:
	pass

func _idle(delta: float) -> void:
	super(delta)
	if order != "idle":
		return
	if home_tile.x >= 0:
		patrol_cd -= delta
		if patrol_cd <= 0.0:
			patrol_cd = randf_range(5.0, 11.0)
			var off := Vector2i(randi_range(-4, 4), randi_range(-4, 4))
			var t := world.nearest_walkable(home_tile + off, home_tile)
			if t.x >= 0:
				order = "move"
				status_text = "Prowling"
				path_to_tile(t)
