class_name ResourceMine
extends Node3D
## A Moonstone Vein. Villagers mine gold here in loads of ten.

var world: GameWorld
var origin := Vector2i.ZERO
var size := 3
var amount := 5000
var alive := true
var team := -1
var display := "Moonstone Vein"

func setup(w: GameWorld, o: Vector2i, gold: int) -> void:
	world = w
	origin = o
	amount = gold

func _ready() -> void:
	add_child(LowPolyMeshFactory.moonstone_mine())

func take(n: int) -> int:
	var got := mini(n, amount)
	amount -= got
	if amount <= 0 and alive:
		alive = false
		world.emit_signal("message", "The Moonstone Vein has run dry", DuskPalette.UI_WARN)
	return got

func center() -> Vector3:
	var c := Vector3((origin.x + size * 0.5) * Defs.TILE, 0, (origin.y + size * 0.5) * Defs.TILE)
	c.y = world.terrain_height(c.x, c.z)
	return c

func display_name() -> String:
	return display
