extends Node
## Autoload. Loads the Shadow of the Fen campaign registry and every mission_XX.json,
## tracks which missions are unlocked and saves progress to user://.

const CAMPAIGN_PATH := "res://missions/campaign.json"
const SAVE_PATH := "user://duskrealm_progress.json"

var campaign: Dictionary = {}
var current_mission := 1
var unlocked := 1
var completed: Array = []
## True once the first scene has run, so command line options only apply to the first launch
var booted := false
## Set by Return to Title so the next scene load shows the title screen
var go_title := false

func _ready() -> void:
	load_campaign()
	load_progress()

func load_campaign() -> void:
	campaign = read_json(CAMPAIGN_PATH)

func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Missing file %s" % path)
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(txt)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Could not parse %s" % path)
		return {}
	return data

func mission_count() -> int:
	return campaign.get("missions", []).size()

func mission_path(n: int) -> String:
	return "res://missions/mission_%02d.json" % n

func load_mission(n: int) -> Dictionary:
	current_mission = n
	return read_json(mission_path(n))

## Mission passwords live in campaign.json, one per mission. Beating a mission reveals the password
## of the next one, and typing any password jumps straight to its mission.
func get_password_for_mission(n: int) -> String:
	for m in campaign.get("missions", []):
		if int(m.get("id", -1)) == n:
			return String(m.get("password", ""))
	return ""

## Returns the mission number 1 to 12 for a password or -1 when the password is unknown.
## Ignores case and any spaces, tabs or line breaks around the word.
func resolve_password(code: String) -> int:
	var c := code.strip_edges().to_upper()
	if c == "":
		return -1
	for m in campaign.get("missions", []):
		if String(m.get("password", "")).to_upper() == c:
			return int(m.get("id", -1))
	return -1

func mission_summaries() -> Array:
	return campaign.get("missions", [])

func is_unlocked(n: int) -> bool:
	return n <= unlocked

func complete_mission(n: int) -> void:
	if not completed.has(n):
		completed.append(n)
	unlocked = maxi(unlocked, mini(n + 1, mission_count()))
	save_progress()

func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) == TYPE_DICTIONARY:
		unlocked = int(data.get("unlocked", 1))
		completed = data.get("completed", [])

func save_progress() -> void:
	var fa := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if fa:
		fa.store_string(JSON.stringify({"unlocked": unlocked, "completed": completed}))
