class_name Defs
extends RefCounted
## Shared gameplay definitions for units, buildings and tiles. Original Shadow of the Fen content only.

const TILE := 2.0
const TEAM_PLAYER := 0
const TEAM_ENEMY := 1

enum Tile { GRASS, ROAD, FOREST, WATER, MINE, BUILDING, BRIDGE, MIRE, DIRT }

const UNITS := {
	"villager": {"name": "Villager", "hp": 40.0, "speed": 3.8, "damage": 3.0, "range": 1.3, "cooldown": 1.4, "sight": 6, "aggro": false,
		"cost_gold": 50, "cost_timber": 0, "train_time": 8.0, "supply": 1, "armour": 0.0,
		"blurb": "Gathers gold and timber and raises new buildings"},
	"warden": {"name": "Lantern Warden", "hp": 95.0, "speed": 3.5, "damage": 9.0, "range": 1.5, "cooldown": 1.1, "sight": 7, "aggro": true,
		"cost_gold": 70, "cost_timber": 20, "train_time": 10.0, "supply": 1, "armour": 2.0,
		"blurb": "Sworn sword of the lantern light"},
	"lamplighter": {"name": "Captive Lamplighter", "hp": 35.0, "speed": 3.6, "damage": 0.0, "range": 1.2, "cooldown": 2.0, "sight": 5, "aggro": false,
		"cost_gold": 0, "cost_timber": 0, "train_time": 1.0, "supply": 0, "armour": 0.0, "blurb": "Free them and bring them home"},
	"lantern_bearer": {"name": "The Lantern Bearer", "hp": 160.0, "speed": 3.0, "damage": 6.0, "range": 1.5, "cooldown": 1.3, "sight": 8, "aggro": false,
		"cost_gold": 0, "cost_timber": 0, "train_time": 1.0, "supply": 0, "armour": 3.0, "blurb": "Carries the first flame of Thornwatch"},
	"raider": {"name": "Mirekin Raider", "hp": 70.0, "speed": 3.4, "damage": 7.0, "range": 1.5, "cooldown": 1.2, "sight": 8, "aggro": true,
		"cost_gold": 0, "cost_timber": 0, "train_time": 9.0, "supply": 1, "armour": 1.0, "blurb": "A bog born raider with eyes like marsh fire"},
	"mire_brute": {"name": "Mire Brute", "hp": 180.0, "speed": 2.8, "damage": 14.0, "range": 1.8, "cooldown": 1.6, "sight": 8, "aggro": true,
		"cost_gold": 0, "cost_timber": 0, "train_time": 14.0, "supply": 2, "armour": 3.0, "blurb": "A hulking horror of the deep fen"},
}

const BUILDINGS := {
	"keep": {"name": "Thornwatch Keep", "size": 3, "hp": 900.0, "cost_gold": 0, "cost_timber": 0, "build_time": 60.0, "supply": 8, "sight": 10,
		"trains": ["villager"], "dropoff": true, "armour": 4.0, "blurb": "Heart of the settlement and store for gold and timber"},
	"homestead": {"name": "Homestead", "size": 2, "hp": 320.0, "cost_gold": 80, "cost_timber": 40, "build_time": 12.0, "supply": 4, "sight": 5,
		"trains": [], "dropoff": false, "armour": 2.0, "blurb": "A warm lit cottage that feeds four more souls"},
	"watchhouse": {"name": "Watchhouse", "size": 3, "hp": 520.0, "cost_gold": 120, "cost_timber": 60, "build_time": 18.0, "supply": 0, "sight": 8,
		"trains": ["warden"], "dropoff": false, "armour": 3.0, "blurb": "Trains Lantern Wardens to guard the borderlands"},
	"mire_hut": {"name": "Mire Hut", "size": 2, "hp": 300.0, "cost_gold": 0, "cost_timber": 0, "build_time": 10.0, "supply": 3, "sight": 5,
		"trains": [], "dropoff": false, "armour": 1.0, "blurb": "A reeking hide shelter"},
	"mire_totem": {"name": "Bone Totem", "size": 1, "hp": 200.0, "cost_gold": 0, "cost_timber": 0, "build_time": 10.0, "supply": 0, "sight": 6,
		"trains": [], "dropoff": false, "armour": 2.0, "blurb": "Its green eyes watch the marsh"},
	"mire_stronghold": {"name": "Mirekin Stronghold", "size": 3, "hp": 1100.0, "cost_gold": 0, "cost_timber": 0, "build_time": 60.0, "supply": 6, "sight": 9,
		"trains": ["raider"], "dropoff": false, "armour": 4.0, "blurb": "Seat of a Mirekin warlord"},
}

static func cost_text(d: Dictionary) -> String:
	var parts: Array = []
	if int(d.get("cost_gold", 0)) > 0:
		parts.append("%d gold" % int(d["cost_gold"]))
	if int(d.get("cost_timber", 0)) > 0:
		parts.append("%d timber" % int(d["cost_timber"]))
	return " ".join(parts)
