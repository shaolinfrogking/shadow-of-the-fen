extends Node
## Autoload "Graphics". The graphics quality profile (Low, Medium or High) chosen on the title screen or
## pause menu, saved to user:// so it is remembered. The web build starts on Low because browsers on older
## laptops (such as a 2012 MacBook with Intel HD 4000 graphics) struggle with the full dusk look.
## PerfGovernor can drop up to two emergency steps below Low when the frame rate sags and climbs back
## up to the chosen level once it recovers, so the picture never goes above what the player picked.
##
## Effective quality index (tier) used by everything that looks at cost
##   0  Low minus 2   3D at 50% resolution, 2 lantern lights
##   1  Low minus 1   3D at 60% resolution, 4 lantern lights
##   2  Low           3D at 75% resolution, 8 lantern lights, no glow, no sky reflections
##   3  Medium        full resolution, 16 lantern lights, no glow, no sky reflections
##   4  High          full resolution, every light, glow bloom and sky reflections (the original look)

signal changed

enum { LOW, MEDIUM, HIGH }
const NAMES := ["Low", "Medium", "High"]
const CFG_PATH := "user://graphics.cfg"
const SCALES := [0.55, 0.68, 0.85, 1.0, 1.0]
const LIGHT_BUDGET := [2, 4, 8, 16, 100000]

## The level the player picked (the ceiling)
var level := HIGH
## The level actually in use right now, 0..4 (see above)
var tier := 4
var _env: Environment

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	level = LOW if OS.has_feature("web") else HIGH
	var cf := ConfigFile.new()
	if cf.load(CFG_PATH) == OK:
		level = clampi(int(cf.get_value("graphics", "level", level)), LOW, HIGH)
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--gfx="):
			var want := s.trim_prefix("--gfx=").to_lower()
			for i in NAMES.size():
				if NAMES[i].to_lower() == want:
					level = i
	tier = cap()
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--tier="):
			level = HIGH
			tier = clampi(int(String(a).trim_prefix("--tier=")), 0, 4)
	_apply_viewport()
	print("QUALITY start level %s tier %d" % [NAMES[level], tier])

## Highest tier the chosen level allows
func cap() -> int:
	return level + 2

func level_name() -> String:
	return NAMES[level]

## Called by the menus. Saves the choice and applies it straight away.
func set_level(l: int) -> void:
	level = clampi(l, LOW, HIGH)
	var cf := ConfigFile.new()
	cf.set_value("graphics", "level", level)
	cf.save(CFG_PATH)
	set_tier(cap())

func cycle_level() -> void:
	set_level((level + 1) % NAMES.size())

func set_tier(t: int) -> void:
	tier = clampi(t, 0, cap())
	_apply_viewport()
	if _env != null and is_instance_valid(_env):
		apply_environment(_env)
	print("QUALITY level %s tier %d scale %.2f lights %d" % [NAMES[level], tier, render_scale(), light_budget()])
	changed.emit()

func render_scale() -> float:
	return SCALES[tier]

func light_budget() -> int:
	return LIGHT_BUDGET[tier]

func _apply_viewport() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = false
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = render_scale()

## Applied to the mission's WorldEnvironment when it is built and whenever the tier changes
func apply_environment(env: Environment) -> void:
	_env = env
	var full := tier >= 4
	env.glow_enabled = full
	# A sky shader that animates (twinkling stars) forces the sky reflection map to be rebuilt every frame,
	# which is very costly on weak graphics. Below High the water simply skips the sky reflection.
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG if full else Environment.REFLECTION_SOURCE_DISABLED
	if env.sky:
		env.sky.radiance_size = Sky.RADIANCE_SIZE_128 if full else Sky.RADIANCE_SIZE_32
