extends Node3D
## Shadow of the Fen  main scene. Loads the current mission through CampaignManager and LevelLoader
## then wires up fog of war, the camera rig, command controller, Mirekin AI, objectives and HUD.
## Command line options (after --)
##   --mission=N             load mission N (default is the campaign's current mission)
##   --capture=PATH.png      render a showcase scene and save a screenshot then quit
##   --capture-eye=PATH.png  also save an eye level exploration screenshot
##   --autotest              play Mission 1 automatically without rendering and report the result
##   --check-all             build every mission map 1 to 12 and report
##   --overview              high angle capture that shows the whole fog of war shroud
##   --no-fog                disable fog of war
##   --password=CODE         start the mission that a password unlocks
##   --show-password=TEXT    capture with the Password panel open and TEXT typed in
##   --show-victory          capture with the victory screen open
##   --passwordtest          check every mission password and that each one loads its mission
##   --show-title            show the title screen even with other options (use with --capture)
##   --show-credits          with --show-title, capture with the Credits panel open
##   --show-pause            capture with the Pause menu open
##   --select-one=KIND       capture with one unit of that kind selected
##   --focus-tile=X,Y        centre a capture close on that tile with the fog lifted
##   --playtest              play the loaded mission with the scripted test commander and report
##   --kill-bearer           with --playtest, slay the Lantern Bearer to prove escort defeat fires
##   --capture-final=PATH    with --playtest, save a rendered screenshot of the end screen
##   --uitest                drive the real menus, mouse and keyboard with Godot input events
##   --gfx=low|medium|high   pick the graphics quality level (see GraphicsSettings.gd)
##   --tier=N                force the effective quality tier 0..4, usually with --nogov
##   --nogov                 do not add the PerfGovernor
##   --audiotest             step the MusicManager through ambient, combat, calm and victory and report

var world: GameWorld
var fog: FogOfWar
var rig: CameraRig
var controller: RTSController
var hud: HUD
var tracker: ObjectiveTracker
var ai: MirekinAI
var mission: Dictionary = {}
var args: Dictionary = {}
var title: TitleScreen
var tutorial: Tutorial

const SKIP_TITLE := ["tuttest", "mission", "password", "autotest", "check-all", "audiotest", "passwordtest", "capture", "playtest", "bench"]

func _ready() -> void:
	_parse_args()
	_hide_web_loading.call_deferred()
	var first := not CampaignManager.booted
	CampaignManager.booted = true
	if not first:
		# Command line options only apply to the first scene, later loads come from the menus
		args = {}
	elif args.has("uitest"):
		var harness: Node = load("res://scripts/tools/UITest.gd").new()
		harness.name = "UITest"
		get_tree().root.add_child.call_deferred(harness)
	var skip := false
	for k in SKIP_TITLE:
		if args.has(k):
			skip = true
	if args.has("show-title") or CampaignManager.go_title or (first and not skip and not args.has("check-all")):
		CampaignManager.go_title = false
		_show_title()
		return
	if args.has("check-all"):
		_check_all()
		return
	if args.has("passwordtest"):
		_password_test()
		return
	var n := int(args.get("mission", CampaignManager.current_mission))
	if args.has("password"):
		n = CampaignManager.resolve_password(String(args["password"]))
		if n < 0:
			push_error("Unknown mission password %s" % String(args["password"]))
			MusicManager.quit_clean(3)
			return
	mission = CampaignManager.load_mission(n)
	if mission.is_empty():
		push_error("Mission %d could not be loaded" % n)
		MusicManager.quit_clean(2)
		return
	var t_build := Time.get_ticks_usec()
	_build_mission()
	if args.has("bench"):
		print("BENCH build_mission ms %.1f  (MusicManager._ready ms %.1f)" % [float(Time.get_ticks_usec() - t_build) / 1000.0, MusicManager.ready_ms])
	MusicManager.start_mission(int(mission.get("id", n)))
	if args.has("audiotest"):
		_run_audiotest()
	elif args.has("capture"):
		_run_capture()
	elif args.has("autotest"):
		_run_autotest()
	elif args.has("reachprobe"):
		_reach_probe()
	elif args.has("playtest"):
		_run_playtest()
	elif args.has("bench"):
		_run_bench()
	elif args.has("tuttest"):
		_run_tuttest()
	else:
		get_tree().paused = true
		if DisplayServer.get_name() != "headless":
			# compile the selection ring and placement ghost shaders (see _hide_web_loading)
			# (the actual prewarm runs in _hide_web_loading, after the page cover is gone, so a slow GPU can
			# never keep the cover up)
			_prewarming = true
		hud.show_briefing()

## --tuttest  walks the Mission 1 tutorial through every tip with real commands and checks each one advances
func _run_tuttest() -> void:
	get_tree().paused = false
	rig.input_enabled = false
	var was_done := Tutorial.is_done()
	tutorial = Tutorial.new()
	add_child(tutorial)
	tutorial.setup(self, false)
	tutorial.start()
	var vills := _player_units("villager")
	var acts := [
		func(): tutorial.advance(),
		func(): rig.dist += 3.0,
		func(): controller.select([vills[0]]),
		func(): controller.select(controller.own_units() + _player_units("villager") + _player_units("warden")),
		func():
			for u in controller.own_units():
				u.command_move(world.player_start + Vector2i(2, 2)),
		func(): vills[1].command_gather_gold(world.mines[0]),
		func(): vills[2].command_gather_timber(world.nearest_tree(world.world_to_tile(vills[2].position), 30)),
		func():
			controller.select([vills[3]])
			for r in range(2, 12):
				var done := false
				for y in range(-r, r + 1):
					for x in range(-r, r + 1):
						if not done and world.can_place("homestead", world.player_start + Vector2i(x, y)):
							done = controller.place_at("homestead", world.player_start + Vector2i(x, y))
				if done:
					break,
		func():
			for b in world.buildings:
				if b.kind == "keep" and b.team == 0:
					b.queue_unit("villager"),
		func(): tutorial.advance(),
		func(): tutorial.advance(),
	]
	var ok := true
	for k in acts.size():
		var before := tutorial.i
		var text := tutorial.lbl_text.text
		(acts[k] as Callable).call()
		for f in 12:
			await get_tree().process_frame
			if tutorial.i != before:
				break
		var moved := tutorial.i != before
		ok = ok and moved
		print("TUTTEST tip %d %s  %s" % [k + 1, "advanced" if moved else "STUCK", text])
	ok = ok and tutorial.i == -1 and Tutorial.is_done() and not tutorial.panel.visible
	print("TUTTEST RESULT %s" % ("pass" if ok else "FAIL"))
	Tutorial.set_done(was_done)
	MusicManager.quit_clean(0)

func _is_test_run() -> bool:
	for k in ["tuttest", "autotest", "playtest", "bench", "capture", "audiotest", "check-all", "passwordtest", "reachprobe"]:
		if args.has(k):
			return true
	return false

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var eq := s.find("=")
		if eq >= 0:
			args[s.substr(0, eq)] = s.substr(eq + 1)
		else:
			args[s] = true

func _build_mission() -> void:
	world = GameWorld.new()
	add_child(world)
	LevelLoader.build(world, mission, self)
	fog = FogOfWar.new()
	fog.name = "FogOfWar"
	add_child(fog)
	world.fog = fog
	fog.setup(world)
	if args.has("no-fog"):
		fog.set_enabled(false)
	fog.update_now(1.0)
	rig = CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	rig.setup(world, world.tile_center(world.player_start))
	controller = RTSController.new()
	controller.name = "Controller"
	add_child(controller)
	controller.setup(world, rig)
	ai = MirekinAI.new()
	ai.name = "MirekinAI"
	add_child(ai)
	ai.setup(world, mission)
	tracker = ObjectiveTracker.new()
	tracker.name = "Objectives"
	add_child(tracker)
	tracker.setup(world, mission)
	hud = HUD.new()
	add_child(hud)
	hud.setup(self)
	tracker.victory.connect(_on_victory)
	tracker.defeat.connect(_on_defeat)
	# The step by step guide, started on Mission 1 the first time and shown again with H or the pause menu
	if not _is_test_run():
		tutorial = Tutorial.new()
		add_child(tutorial)
		tutorial.setup(self, int(mission.get("id", 1)) == 1 and not Tutorial.is_done())
	if ((DisplayServer.get_name() != "headless" and not args.has("capture") and not args.has("check-all")) or args.has("governor")) and not args.has("nogov"):
		var gov := PerfGovernor.new()
		gov.name = "PerfGovernor"
		add_child(gov)
		gov.setup(world, args.has("governor"))

func _on_victory() -> void:
	CampaignManager.complete_mission(int(mission.get("id", 1)))
	MusicManager.play_stinger(true)
	if hud:
		hud.show_end(true, "")

func _on_defeat(reason: String) -> void:
	MusicManager.play_stinger(false)
	if hud:
		hud.show_end(false, reason)

## Jumps to the mission a password unlocks. Returns false for an unknown password.
func load_password(code: String) -> bool:
	var n := CampaignManager.resolve_password(code)
	if n < 0:
		return false
	CampaignManager.unlocked = maxi(CampaignManager.unlocked, n)
	restart_mission(n)
	return true

# ------------------------------------------------------------------ title screen
func _show_title() -> void:
	get_tree().paused = false
	title = TitleScreen.new()
	add_child(title)
	title.setup(self)
	if args.has("capture"):
		for i in 20:
			await get_tree().process_frame
		if args.has("show-credits"):
			title.open_credits()
			for i in 20:
				await get_tree().process_frame
		var path := String(args["capture"])
		get_viewport().get_texture().get_image().save_png(path)
		print("CAPTURE saved ", path)
		MusicManager.quit_clean(0)

## Leaves the mission and reloads the scene onto the title screen
func return_to_title() -> void:
	set_web_loading(true)
	CampaignManager.go_title = true
	MusicManager.play_menu()
	get_tree().paused = false
	get_tree().reload_current_scene()

func restart_mission(n: int) -> void:
	CampaignManager.current_mission = n
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		# Building a mission blocks the main thread for a moment, so paint a loading panel first
		# and the browser keeps showing it instead of looking frozen on the old screen.
		# On the web the page cover (sword loading bar) is the only loading screen. Drawing this panel as well
		# left a second, faint "Lighting the lanterns..." showing through the cover behind the sword.
		if not OS.has_feature("web"):
			_show_loading()
		set_web_loading(true)
		await get_tree().process_frame
		await get_tree().process_frame
	get_tree().reload_current_scene()

## In the browser, a page level "Lighting the lanterns..." cover with a spinning ring. The browser animates the
## ring by itself, so it keeps turning even while the game is busy building a map and compiling shaders.
func set_web_loading(on: bool) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.sotfLoading && window.sotfLoading(%s)" % ("true" if on else "false"), true)

## Hides the page cover once the new scene has drawn a few frames (shaders compiled, briefing or title showing)
var _prewarming := false

func _hide_web_loading() -> void:
	for i in 3:
		await get_tree().process_frame
	set_web_loading(false)
	if _prewarming and is_instance_valid(controller):
		# Compile the selection ring and placement ghost shaders behind the briefing, not behind the cover
		_prewarming = false
		controller.prewarm(true)
		for i in 3:
			await get_tree().process_frame
		if is_instance_valid(controller):
			controller.prewarm(false)

func _show_loading() -> void:
	var layer := CanvasLayer.new()
	layer.name = "LoadingLayer"
	layer.layer = 100
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.05, 0.94)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	var l := HUD.mk_label("Lighting the lanterns...", 30, DuskPalette.AMBER)
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.anchor_top = 0.5
	l.anchor_bottom = 0.5
	l.offset_left = -300
	l.offset_right = 300
	l.offset_top = -20
	l.offset_bottom = 20
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(l)
	add_child(layer)

## Steps the whole simulation by hand at a fixed rate. Used by the autotest and the showcase capture.
func fast_forward(seconds: float, dt: float = 1.0 / 20.0) -> void:
	var steps := int(seconds / dt)
	for i in steps:
		world._process(dt)
		for u in world.units.duplicate():
			if is_instance_valid(u):
				u._process(dt)
		for b in world.buildings.duplicate():
			if is_instance_valid(b):
				b._process(dt)
		ai._process(dt)
		tracker._process(dt)
		fog._process(dt)
		MusicManager.tick(dt)
		if tracker.finished:
			return

# ------------------------------------------------------------------ showcase capture
func _player_units(kind: String) -> Array:
	var out: Array = []
	for u in world.units:
		if u.alive and u.team == 0 and u.kind == kind and not u.captive:
			out.append(u)
	return out

func _stage_showcase() -> void:
	var vills := _player_units("villager")
	world.place_building("homestead", 0, Vector2i(14, 30), true)
	world.place_building("homestead", 0, Vector2i(23, 29), true)
	world.place_building("homestead", 0, Vector2i(14, 26), true)
	var site := world.place_building("homestead", 0, Vector2i(22, 32), false)
	if vills.size() > 0:
		vills[0].command_build(site)
	if world.mines.size() > 0:
		for i in range(1, mini(3, vills.size())):
			vills[i].command_gather_gold(world.mines[0])
	if vills.size() > 3:
		vills[3].command_gather_timber(world.nearest_tree(world.world_to_tile(vills[3].position), 20))
	for i in 3:
		var r := world.spawn_unit("raider", 1, Vector2i(29, 37) + Vector2i(i, 0))
		r.command_attack_move(Vector2i(20, 34))
	for w in _player_units("warden"):
		w.command_attack_move(Vector2i(26, 35))
	fast_forward(11.0)
	fog.update_now(1.0)
	controller.select(_player_units("warden") + vills.slice(0, 1))

## Performance benchmark. Stages a busy scene, times each per frame system and then samples real frame
## times and render counters. Use with a real renderer, for example under xvfb with --rendering-driver opengl3.
##   --bench=FRAMES   number of frames to sample (default 240)
func _run_bench() -> void:
	var frames := maxi(int(args.get("bench", 240)), 30)
	if int(mission.get("id", 1)) == 1:
		_stage_showcase()
	# Pad the scene with a crowd so unit heavy costs show up
	var crowd := int(args.get("crowd", 36))
	for i in crowd:
		var k := "warden" if i % 3 != 0 else "villager"
		var t := world.player_start + Vector2i(i % 9 - 4, i / 9 - 1)
		var u := world.spawn_unit(k, Defs.TEAM_PLAYER, t)
		u.command_move(world.player_start + Vector2i((i * 7) % 21 - 10, (i * 5) % 17 - 8))
	rig.input_enabled = false
	get_tree().paused = false
	# Experiment switches so each cost can be isolated
	if args.has("nohud"):
		hud.root.visible = false
	var wenv := get_node_or_null("DuskEnvironment") as WorldEnvironment
	if args.has("noglow") and wenv:
		wenv.environment.glow_enabled = false
	if args.has("nofogenv") and wenv:
		wenv.environment.fog_enabled = false
	if args.has("nolights"):
		for l in get_tree().root.find_children("*", "OmniLight3D", true, false):
			l.visible = false
	if args.has("noshadowtext"):
		for n in hud.root.find_children("*", "Label", true, false):
			(n as Label).add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	if args.has("nounits"):
		world.units_root.visible = false
	if args.has("listprops"):
		var names := {}
		for c in world.props_root.get_children():
			var k := String(c.name).rstrip("0123456789")
			names[k] = int(names.get(k, 0)) + 1
		print("BENCH props ", names)
	if args.has("hide"):
		for nm in String(args["hide"]).split(","):
			for hn in world.props_root.get_children():
				if String(hn.name).begins_with(nm):
					hn.visible = false
	if args.has("selbench"):
		await _run_selbench(frames)
		return
	for i in 10:
		await get_tree().process_frame
	var idle_t0 := Time.get_ticks_usec()
	for i in 40:
		fog.update_now(0.1)
	print("BENCH fog.update_now when nothing moved ms=%.3f" % (float(Time.get_ticks_usec() - idle_t0) / 40000.0))
	var us := {}
	for sys in ["world", "fog", "minimap", "units", "ai_tracker"]:
		us[sys] = 0
	var reps := 40
	for i in reps:
		var t0 := Time.get_ticks_usec()
		world._process(1.0 / 60.0)
		var t1 := Time.get_ticks_usec()
		fog.update_now(0.1)
		var t2 := Time.get_ticks_usec()
		hud._update_minimap()
		var t3 := Time.get_ticks_usec()
		for u in world.units:
			u._process(1.0 / 60.0)
		var t4 := Time.get_ticks_usec()
		ai._process(0.016)
		tracker.evaluate()
		var t5 := Time.get_ticks_usec()
		us["world"] += t1 - t0
		us["fog"] += t2 - t1
		us["minimap"] += t3 - t2
		us["units"] += t4 - t3
		us["ai_tracker"] += t5 - t4
	var line := "BENCH script ms per call  units=%d buildings=%d" % [world.units.size(), world.buildings.size()]
	for k in us:
		line += "  %s=%.3f" % [k, float(us[k]) / reps / 1000.0]
	print(line)
	if args.has("hudcensus"):
		var hc := {}
		var tot := 0
		for n in hud.root.find_children("*", "CanvasItem", true, false):
			var ci := n as CanvasItem
			if not ci.is_visible_in_tree():
				continue
			tot += 1
			var k2 := ci.get_class() + (":" + String(ci.get_script().get_global_name()) if ci.get_script() else "")
			hc[k2] = int(hc.get(k2, 0)) + 1
		print("BENCH hud visible canvas items ", tot, " ", hc)
		var labels := 0
		for n in hud.root.find_children("*", "Label", true, false):
			if (n as Label).is_visible_in_tree() and (n as Label).text.length() > 0:
				labels += 1
		print("BENCH hud nonempty labels ", labels)
	if args.has("census"):
		var census := {}
		for n in get_tree().root.find_children("*", "VisualInstance3D", true, false):
			var top := ""
			var q: Node = n
			while q != null and q.get_parent() != null and q.get_parent() != world and q.get_parent() != self:
				q = q.get_parent()
			top = String(q.name) if q != null else "?"
			if q.get_parent() == world.units_root or (q.get_parent() != null and q.get_parent().get_parent() == world.units_root):
				top = "UNIT"
			var surfaces := 1
			if n is MeshInstance3D and (n as MeshInstance3D).mesh:
				surfaces = (n as MeshInstance3D).mesh.get_surface_count()
			var key := "%s:%s" % [n.get_class(), top if top in ["Terrain", "Pinewood", "HorizonPines", "UNIT", "OuterGround", "Water"] else ("Buildings" if world.buildings_root.is_ancestor_of(n) else ("Units" if world.units_root.is_ancestor_of(n) else "Props"))]
			var e: Array = census.get(key, [0, 0])
			e[0] += 1
			e[1] += surfaces
			census[key] = e
		print("BENCH census (nodes, surfaces) ", census)
		var lights := get_tree().root.find_children("*", "OmniLight3D", true, false)
		print("BENCH omni lights ", lights.size())
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var rcpu := 0.0
	var pt := 0.0
	var samples: Array = []
	var last := Time.get_ticks_usec()
	var draw := 0
	var objs := 0
	var prims := 0
	var proc := 0.0
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		samples.append(float(now - last) / 1000.0)
		last = now
		rcpu += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()
		pt += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		if i % 20 == 0:
			var dw: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			draw = maxi(draw, int(dw))
			objs = maxi(objs, int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
			prims = maxi(prims, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			proc = maxf(proc, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	var tail_sum := 0.0
	var tail_n := mini(100, samples.size())
	for i in tail_n:
		tail_sum += float(samples[samples.size() - 1 - i])
	print("BENCH last %d frames avg=%.2fms" % [tail_n, tail_sum / tail_n])
	print("BENCH cpu render avg=%.2fms  process avg=%.2fms" % [rcpu / frames, pt / frames])
	samples.sort()
	var sum := 0.0
	for x in samples:
		sum += float(x)
	print("BENCH frames=%d avg=%.2fms median=%.2fms p95=%.2fms worst=%.2fms  draw_calls=%d objects=%d primitives=%d script_process_max=%.2fms" % [frames, sum / frames, samples[frames / 2], samples[int(frames * 0.95)], samples[frames - 1], draw, objs, prims, proc])
	MusicManager.quit_clean(0)

## Select all and group move benchmark (--bench=FRAMES --selbench). Measures plain play, then everything
## selected, then everything selected while a group move is ordered every half second, like a player
## clicking around with a big selection.
func _run_selbench(frames: int) -> void:
	if args.has("pathbench"):
		var goals: Array = []
		for gi in 60:
			goals.append(world.nearest_walkable(Vector2i(randi() % world.w, randi() % world.h), world.player_start))
		for jmp in [false, true]:
			world.astar.jumping_enabled = jmp
			var tp := Time.get_ticks_usec()
			var npts := 0
			for g in goals:
				npts += world.find_path(world.tile_center(world.player_start), g).size()
			print("BENCH path jumping=%s ms per path=%.3f waypoints=%d" % [jmp, float(Time.get_ticks_usec() - tp) / 1000.0 / goals.size(), npts])
		world.astar.jumping_enabled = false
		var tq := Time.get_ticks_usec()
		for k in 20:
			controller.pick_tree(get_viewport().get_visible_rect().size * 0.5)
		print("BENCH pick_tree ms=%.3f" % (float(Time.get_ticks_usec() - tq) / 20000.0))
	controller.select([])
	rig.focus = world.tile_center(world.player_start)
	rig.apply()
	for i in 20:
		await get_tree().process_frame
	var res := {}
	res["none"] = await _sample_frames(frames, false)
	var vs := get_viewport().get_visible_rect().size
	var t0 := Time.get_ticks_usec()
	controller.box_select(Rect2(Vector2.ZERO, vs))
	var t_box := float(Time.get_ticks_usec() - t0) / 1000.0
	print("BENCH selbench selected=%d box_select ms=%.2f" % [controller.selected.size(), t_box])
	_sys_times("selected")
	res["selected"] = await _sample_frames(frames, false)
	var cmd_ms: Array = []
	var pts := [vs * Vector2(0.62, 0.55), vs * Vector2(0.4, 0.6), vs * Vector2(0.5, 0.45), vs * Vector2(0.3, 0.5)]
	for k in 8:
		var t1 := Time.get_ticks_usec()
		controller.issue_command(pts[k % pts.size()])
		cmd_ms.append(float(Time.get_ticks_usec() - t1) / 1000.0)
		await get_tree().process_frame
	var t2 := Time.get_ticks_usec()
	var tr := controller.pick_tree(vs * 0.5)
	print("BENCH selbench pick_tree ms=%.2f trees=%d  issue_command ms %s" % [float(Time.get_ticks_usec() - t2) / 1000.0, world.trees.size(), str(cmd_ms)])
	_sys_times("moving")
	res["moving"] = await _sample_frames(frames, true, pts)
	for k in res:
		var s: Dictionary = res[k]
		print("BENCH selbench %-9s avg=%.2fms p95=%.2fms worst=%.2fms process=%.2fms draw_calls=%d" % [k, s["avg"], s["p95"], s["worst"], s["proc"], s["draw"]])
	MusicManager.quit_clean(0)

func _sys_times(label: String) -> void:
	var us := {"world": 0, "fog": 0, "minimap": 0, "units": 0, "card": 0, "hudtop": 0, "ctrl": 0}
	var reps := 20
	for i in reps:
		var t0 := Time.get_ticks_usec()
		world._process(1.0 / 60.0)
		var t1 := Time.get_ticks_usec()
		fog.update_now(0.1)
		var t2 := Time.get_ticks_usec()
		hud._update_minimap()
		var t3 := Time.get_ticks_usec()
		for u in world.units:
			u._process(1.0 / 60.0)
		var t4 := Time.get_ticks_usec()
		hud._update_card()
		var t5 := Time.get_ticks_usec()
		hud._refresh_top()
		hud._refresh_affordability()
		var t6 := Time.get_ticks_usec()
		controller._process(1.0 / 60.0)
		var t7 := Time.get_ticks_usec()
		us["world"] += t1 - t0
		us["fog"] += t2 - t1
		us["minimap"] += t3 - t2
		us["units"] += t4 - t3
		us["card"] += t5 - t4
		us["hudtop"] += t6 - t5
		us["ctrl"] += t7 - t6
	var line := "BENCH selbench systems %s ms per call" % label
	for k in us:
		line += "  %s=%.3f" % [k, float(us[k]) / reps / 1000.0]
	print(line)

func _sample_frames(frames: int, click: bool, pts: Array = []) -> Dictionary:
	var samples: Array = []
	var last := Time.get_ticks_usec()
	var pt := 0.0
	var draw := 0
	for i in frames:
		if click and i % 30 == 0:
			controller.issue_command(pts[(i / 30) % pts.size()])
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		samples.append(float(now - last) / 1000.0)
		last = now
		pt += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		draw = maxi(draw, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	var sum := 0.0
	for x in samples:
		sum += float(x)
	samples.sort()
	return {"avg": sum / frames, "p95": samples[int(frames * 0.95)], "worst": samples[frames - 1], "proc": pt / frames, "draw": draw}

func _run_capture() -> void:
	if int(mission.get("id", 1)) == 1:
		_stage_showcase()
	if args.has("select-one"):
		var pick := _player_units(String(args["select-one"]))
		if not pick.is_empty():
			controller.select([pick[0]])
	var cap: Dictionary = mission.get("showcase", {})
	var rc: Array = cap.get("rts_focus", [44, 60])
	rig.focus = Vector3(float(rc[0]), 0, float(rc[1]))
	rig.yaw = deg_to_rad(float(cap.get("rts_yaw", 22.0)))
	rig.dist = float(cap.get("rts_dist", 30.0))
	rig.tilt = deg_to_rad(float(cap.get("rts_tilt", 30.0)))
	if args.has("focus-tile"):
		var ft := String(args["focus-tile"]).split(",")
		var fp := world.tile_center(Vector2i(int(ft[0]), int(ft[1])))
		rig.focus = Vector3(fp.x, 0, fp.z)
		rig.dist = 14.0
		rig.tilt = deg_to_rad(28.0)
		fog.set_enabled(false)
	rig.input_enabled = false
	if args.has("overview"):
		rig.focus = Vector3(world.w * Defs.TILE * 0.45, 0, world.h * Defs.TILE * 0.5)
		rig.tilt = deg_to_rad(64.0)
		rig.dist = 105.0
		rig.yaw = 0.0
	rig.apply()
	if args.has("show-victory"):
		hud.show_end(true, "")
	if args.has("show-pause"):
		hud.open_pause()
	if args.has("show-password"):
		hud.open_password()
		hud.pw_edit.text = String(args["show-password"]) if typeof(args["show-password"]) == TYPE_STRING else ""
		hud.pw_try()
	for i in 30:
		await get_tree().process_frame
	var path := String(args["capture"])
	get_viewport().get_texture().get_image().save_png(path)
	print("CAPTURE saved ", path)
	if args.has("capture-eye"):
		# Use the same smooth blend the player sees when pressing V and wait for it to settle
		rig.set_eye_mode(true)
		var frames := 0
		while rig.blending() and frames < 600:
			await get_tree().process_frame
			frames += 1
		print("CAPTURE eye level blend settled after ", frames, " frames")
		var ep: Array = cap.get("eye_pos", [50, 74])
		rig.eye_pos = Vector3(float(ep[0]), 0, float(ep[1]))
		rig.eye_yaw = deg_to_rad(float(cap.get("eye_yaw", 30.0)))
		rig.eye_pitch = deg_to_rad(float(cap.get("eye_pitch", 4.0)))
		rig.apply()
		for i in 30:
			await get_tree().process_frame
		var p2 := String(args["capture-eye"])
		get_viewport().get_texture().get_image().save_png(p2)
		print("CAPTURE saved ", p2)
	MusicManager.quit_clean()

# ------------------------------------------------------------------ autotest
func _find_spot(kind: String) -> Vector2i:
	var keep_t := world.player_start
	for b in world.buildings:
		if b.kind == "keep" and b.team == 0:
			keep_t = b.origin + Vector2i(1, 1)
	for r in range(3, 16):
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(y)) != r:
					continue
				var o := keep_t + Vector2i(x, y)
				var size: int = Defs.BUILDINGS[kind]["size"]
				var ok := world.can_place(kind, o - Vector2i(1, 1), false) and world.can_place(kind, o, false)
				if ok:
					for yy in size:
						for xx in size:
							if world.tile_type(o + Vector2i(xx, yy)) == Defs.Tile.ROAD:
								ok = false
				if ok:
					return o
	return Vector2i(-1, -1)

func _auto_tick() -> void:
	var vills := _player_units("villager")
	var gold_workers := 0
	for v in vills:
		if v.order == "gather" and v.res_kind == "gold":
			gold_workers += 1
	var sites: Array = []
	for b in world.buildings:
		if b.alive and b.team == 0 and not b.complete:
			sites.append(b)
	for v in vills:
		if v.order == "idle" and not sites.is_empty():
			v.command_build(sites[0])
		elif v.order == "idle":
			if gold_workers <= vills.size() / 2 and world.mines.size() > 0:
				v.command_gather_gold(world.mines[0])
				gold_workers += 1
			else:
				var t := world.nearest_tree(world.world_to_tile(v.position), 24)
				if t.x >= 0:
					v.command_gather_timber(t)
	var homes := world.count_buildings("homestead", 0, false)
	var watch := world.count_buildings("watchhouse", 0, false)
	var want := ""
	if watch == 0 and homes >= 2:
		want = "watchhouse"
	elif homes < 6:
		want = "homestead"
	if want != "" and world.can_afford(0, Defs.BUILDINGS[want]) and not vills.is_empty():
		var spot := _find_spot(want)
		if spot.x >= 0:
			controller.select([vills[0]])
			if controller.place_at(want, spot):
				print("  t=%d placed %s at %s" % [int(world.elapsed), want, spot])
	for b in world.buildings:
		if b.team == 0 and b.complete and b.queue.is_empty():
			if b.kind == "keep" and vills.size() < 7:
				b.queue_unit("villager")
			elif b.kind == "watchhouse" and _player_units("warden").size() < 5:
				b.queue_unit("warden")

func _run_autotest() -> void:
	print("AUTOTEST mission ", mission.get("id"), " ", mission.get("title"))
	var g0 := int(world.res[0]["gold"])
	var t0 := int(world.res[0]["timber"])
	var gathered := {"gold": 0, "timber": 0}
	world.resources_changed.connect(func(): pass)
	var last_gold := g0
	var last_timber := t0
	var explored0 := 0
	for i in fog.explored.size():
		explored0 += fog.explored[i]
	var limit := 1500.0
	while world.elapsed < limit and not tracker.finished:
		_auto_tick()
		fast_forward(1.0)
		var g := int(world.res[0]["gold"])
		var tm := int(world.res[0]["timber"])
		if g > last_gold:
			gathered["gold"] += g - last_gold
		if tm > last_timber:
			gathered["timber"] += tm - last_timber
		last_gold = g
		last_timber = tm
		if int(world.elapsed) % 60 == 0:
			print("  t=%d gold %d timber %d homesteads %d watchhouse %d villagers %d wardens %d raiders slain %d supply %d of %d" % [int(world.elapsed), g, tm, world.count_buildings("homestead", 0), world.count_buildings("watchhouse", 0), _player_units("villager").size(), _player_units("warden").size(), int(world.kills.get("raider", 0)), world.supply_used(0), world.supply_cap(0)])
	var explored1 := 0
	for i in fog.explored.size():
		explored1 += fog.explored[i]
	print("AUTOTEST gathered gold %d timber %d" % [gathered["gold"], gathered["timber"]])
	print("AUTOTEST fog explored tiles %d at start then %d" % [explored0, explored1])
	print("AUTOTEST raiders slain %d  player losses %s" % [int(world.kills.get("raider", 0)), world.losses])
	for o in tracker.objectives:
		print("AUTOTEST objective %s %d of %d done %s" % [o["text"], int(o["progress"]), int(o["count"]), o["done"]])
	print("AUDIO hooks  ", MusicManager.summary())
	print("AUDIO sfx played  ", MusicManager.sfx_played)
	print("AUDIO music transitions  ", MusicManager.transitions.size(), "  first ", MusicManager.transitions.slice(0, 4), "  last ", MusicManager.transitions.slice(-3))
	print("AUDIO state ", MusicManager.state, "  streams loaded ", MusicManager._streams.size(), " music ", MusicManager._sfx_streams.size(), " sfx")
	print("AUTOTEST RESULT ", tracker.outcome if tracker.outcome != "" else "timeout", " at t=", int(world.elapsed))
	MusicManager.quit_clean(0 if tracker.outcome == "victory" else 1)

# ------------------------------------------------------------------ mission playtest commander
## A scripted commander that plays a mission through the real simulation. It gathers, builds,
## trains, defends, attacks, frees captives and escorts exactly as a player would order it, but
## it does know where enemy buildings and captives are even under fog of war.
var _bot_state := "gather"
var _bot_follow_cd := 0.0
var _bot_last_target := ""
var _bot_killed_bearer := false

func _pt(text: String) -> void:
	print("  t=%d %s" % [int(world.elapsed), text])

func _fighters() -> Array:
	var out: Array = []
	for u in world.units:
		if u.alive and u.team == Defs.TEAM_PLAYER and not u.captive and u.kind == "warden":
			out.append(u)
	return out

func _keep() -> Building:
	for b in world.buildings:
		if b.alive and b.team == Defs.TEAM_PLAYER and b.kind == "keep":
			return b
	return null

func _centroid(list: Array) -> Vector3:
	var c := Vector3.ZERO
	for u in list:
		c += u.position
	return c / maxf(1.0, float(list.size()))

func _home_tile() -> Vector2i:
	var k := _keep()
	if k:
		return k.origin + Vector2i(1, k.size + 1)
	return world.player_start

func _nearest_enemy_building(kind: String, from: Vector3) -> Building:
	var best: Building = null
	var bd := INF
	for b in world.buildings:
		if b.alive and b.team == Defs.TEAM_ENEMY and (kind == "any" or b.kind == kind):
			var d := from.distance_to(b.position)
			if d < bd:
				bd = d
				best = b
	return best

func _nearest_enemy_unit(from: Vector3) -> Unit:
	var best: Unit = null
	var bd := INF
	for u in world.units:
		if u.alive and u.team == Defs.TEAM_ENEMY:
			var d := from.distance_to(u.position)
			if d < bd:
				bd = d
				best = u
	return best

func _nearest_captive(tag: String, from: Vector3) -> Unit:
	var best: Unit = null
	var bd := INF
	for u in world.units:
		if u.alive and u.captive and u.tag == tag:
			var d := from.distance_to(u.position)
			if d < bd:
				bd = d
				best = u
	return best

func _area_centre(o: Dictionary) -> Vector2i:
	var area: Array = o.get("area", [0, 0, 1, 1])
	return Vector2i(int(area[0]) + int(area[2]) / 2, int(area[1]) + int(area[3]) / 2)

func _bot_target(from: Vector3) -> Dictionary:
	for o in tracker.objectives:
		if o["done"] or not (o["required"] or o.get("victory_alone", false)):
			continue
		match String(o["type"]):
			"destroy_building":
				var b := _nearest_enemy_building(String(o["kind"]), from)
				if b:
					return {"mode": "attack", "tile": b.origin, "what": b.display_name()}
			"destroy_all":
				var b2 := _nearest_enemy_building("any", from)
				if b2:
					return {"mode": "attack", "tile": b2.origin, "what": b2.display_name()}
				if o.get("include_units", false):
					var u := _nearest_enemy_unit(from)
					if u:
						return {"mode": "attack", "tile": world.world_to_tile(u.position), "what": u.display_name()}
			"rescue":
				var c := _nearest_captive(String(o.get("tag", "captive")), from)
				if c:
					return {"mode": "rescue", "tile": world.world_to_tile(c.position), "what": "the captive %s" % c.display_name()}
			"reach", "escort":
				return {"mode": String(o["type"]), "tile": _area_centre(o), "what": "the objective area"}
			_:
				return {"mode": "defend", "what": String(o["type"])}
	return {"mode": "defend", "what": "nothing left"}

func _bot_economy() -> void:
	if _keep() == null:
		return
	var vills := _player_units("villager")
	var sites: Array = []
	for b in world.buildings:
		if b.alive and b.team == Defs.TEAM_PLAYER and not b.complete:
			sites.append(b)
	var mine = null
	for mn in world.mines:
		if mn.amount > 0 and (mine == null or mn.center().distance_to(_keep().position) < mine.center().distance_to(_keep().position)):
			mine = mn
	var gold_workers := 0
	for v in vills:
		if v.order == "gather" and v.res_kind == "gold":
			gold_workers += 1
	for v in vills:
		if v.order != "idle":
			continue
		if not sites.is_empty():
			v.command_build(sites[0])
		elif mine != null and gold_workers <= vills.size() / 2:
			v.command_gather_gold(mine)
			gold_workers += 1
		else:
			var t := world.nearest_tree(world.world_to_tile(v.position), 30)
			if t.x >= 0:
				v.command_gather_timber(t)
	# timber piles up far faster than it is spent, so move woodcutters to the vein when stocks are high
	if mine != null and int(world.res[0]["timber"]) > 350 and gold_workers < int(vills.size() * 0.75):
		for v in vills:
			if v.order == "gather" and v.res_kind == "timber":
				v.command_gather_gold(mine)
				break
	var want := ""
	for o in tracker.objectives:
		if String(o["type"]) == "build" and not o["done"] and world.count_buildings(String(o["kind"]), 0, false) < int(o["count"]):
			want = String(o["kind"])
			break
	if want == "" and world.supply_used(0) >= world.supply_cap(0) - 1 and world.supply_cap(0) < 40:
		want = "homestead"
	if want == "" and world.count_buildings("watchhouse", 0, false) == 0:
		want = "watchhouse"
	if want != "" and sites.size() < 2 and not vills.is_empty() and world.can_afford(0, Defs.BUILDINGS[want]):
		var spot := _find_spot(want)
		if spot.x >= 0:
			controller.select([vills[0]])
			if controller.place_at(want, spot):
				_pt("placed %s" % Defs.BUILDINGS[want]["name"])
	for b in world.buildings:
		if b.team == Defs.TEAM_PLAYER and b.alive and b.complete and b.queue.is_empty():
			if b.kind == "keep" and vills.size() < 7:
				b.queue_unit("villager")
			elif b.kind == "watchhouse":
				b.queue_unit("warden")

func _bot_defend(army: Array) -> void:
	var home := world.tile_center(_home_tile())
	var e := world.find_enemy_near(home, Defs.TEAM_PLAYER, 26.0 * Defs.TILE, false)
	for u in army:
		if e and (u.order == "idle" or u.order == "move"):
			u.command_attack_move(world.world_to_tile(e.position))
		elif u.order == "idle" and u.position.distance_to(home) > 12.0 * Defs.TILE:
			u.command_move(_home_tile())

func _bot_attack(army: Array, goal: Vector2i) -> void:
	for u in army:
		if u.order == "idle" or u.order == "move" or (u.order == "attack_move" and u.attack_move_goal != goal):
			u.command_attack_move(goal)

var _bot_broken := 0
var _bot_base_threshold := -1

func _bot_tick() -> void:
	_bot_economy()
	var army := _fighters()
	var from := _centroid(army) if not army.is_empty() else world.tile_center(_home_tile())
	var tgt := _bot_target(from)
	var has_keep := _keep() != null
	var gold_left := false
	for mn in world.mines:
		if mn.amount > 0:
			gold_left = true
	# after a broken assault mass a slightly bigger host before marching again
	if _bot_base_threshold < 0:
		# outnumber the Mirekin host before the first assault, from 7 up to 12 Wardens
		_bot_base_threshold = clampi(world.count_units("any", 1) + 1, 7, 12)
	var threshold := (mini(_bot_base_threshold + 2, 12) if _bot_broken > 0 else _bot_base_threshold) if has_keep and gold_left else 1
	var desc := "%s %s" % [tgt["mode"], tgt.get("what", "")]
	if desc != _bot_last_target:
		_bot_last_target = desc
		_pt("commander goal  %s" % desc)
	if String(tgt["mode"]) == "defend":
		_bot_defend(army)
	else:
		if _bot_state == "gather" and army.size() >= threshold:
			_bot_state = "attack"
			_pt("army of %d Wardens marches out" % army.size())
		elif _bot_state == "attack" and army.size() <= (2 if has_keep and gold_left else 0):
			_bot_state = "gather"
			_bot_broken += 1
			_pt("army broken with %d Wardens left, regrouping" % army.size())
		if _bot_state == "attack":
			_bot_attack(army, tgt["tile"])
		else:
			_bot_defend(army)
	_bot_followers(army)

func _bot_followers(army: Array) -> void:
	_bot_follow_cd -= 1.0
	if _bot_follow_cd > 0.0:
		return
	_bot_follow_cd = 3.0
	var centre := _centroid(army)
	for o in tracker.objectives:
		var typ := String(o["type"])
		if typ != "reach" and typ != "escort":
			continue
		var tag := String(o.get("tag", ""))
		var goal := _area_centre(o)
		var all_free := true
		for u in world.units:
			if u.alive and u.tag == tag and u.captive:
				all_free = false
		var near_goal := army.is_empty() or centre.distance_to(world.tile_center(goal)) < 12.0 * Defs.TILE
		for u in world.units:
			if not u.alive or u.captive or u.tag != tag or u.team != Defs.TEAM_PLAYER:
				continue
			var go_home := (typ == "reach" and all_free) or (typ == "escort" and near_goal)
			if go_home:
				if u.order != "move" or u.goal_tile != goal:
					u.command_move(goal)
			elif not army.is_empty() and u.position.distance_to(centre) > 4.0 * Defs.TILE:
				u.command_move(world.world_to_tile(centre))

func _run_playtest() -> void:
	var id := int(mission.get("id", 0))
	print("PLAYTEST mission %d %s" % [id, mission.get("title")])
	var limit := float(args.get("limit", 1800))
	var last_done := {}
	var survive_seen: Array = []
	while world.elapsed < limit and not tracker.finished:
		_bot_tick()
		if args.has("kill-bearer") and world.elapsed >= 30.0 and not _bot_killed_bearer:
			for u in world.units:
				if u.alive and u.tag == "bearer":
					_bot_killed_bearer = true
					_pt("TEST slaying the Lantern Bearer on purpose")
					u.take_damage(99999.0, null)
		fast_forward(1.0)
		for o in tracker.objectives:
			var key := String(o["id"])
			if o["done"] and not last_done.get(key, false):
				_pt("OBJECTIVE DONE  %s  (%d of %d)" % [o["text"], int(o["progress"]), int(o["count"])])
			last_done[key] = o["done"]
			if String(o["type"]) == "survive" and int(world.elapsed) % 120 == 0:
				survive_seen.append("%s at t=%d" % [int(o["progress"]), int(world.elapsed)])
		if int(world.elapsed) % 120 == 0:
			var parts: Array = []
			for o in tracker.objectives:
				parts.append("%s %d of %d" % [o.get("short", o["id"]), int(o["progress"]), int(o["count"])])
			_pt("status  Wardens %d  villagers %d  enemy units %d  enemy buildings %d  raids sent %d of %d  gold %d timber %d  objectives %s" % [_fighters().size(), _player_units("villager").size(), world.count_units("any", 1), world.count_buildings("any", 1, false), ai.next_raid, ai.raids.size(), int(world.res[0]["gold"]), int(world.res[0]["timber"]), ", ".join(parts)])
			if args.has("pt-debug"):
				var army := _fighters()
				var c := _centroid(army) if not army.is_empty() else world.tile_center(_home_tile())
				var tg := _bot_target(c)
				var orders := {}
				for u in army:
					orders[u.order] = int(orders.get(u.order, 0)) + 1
				var gt: Vector2i = tg.get("tile", Vector2i(-1, -1))
				var plen := world.find_path(c, gt).size() if gt.x >= 0 else -1
				_pt("debug  state %s  army at %s  goal %s %s  path %d  orders %s" % [_bot_state, str(world.world_to_tile(c)), str(gt), String(tg.get("what", "")), plen, str(orders)])
	for o in tracker.objectives:
		print("PLAYTEST objective  %s  %d of %d  done %s  required %s" % [o["text"], int(o["progress"]), int(o["count"]), o["done"], o["required"]])
	if not survive_seen.is_empty():
		print("PLAYTEST survive timer samples  ", ", ".join(survive_seen))
	print("PLAYTEST raids launched %d of %d  enemy kills %s  player losses %s" % [ai.next_raid, ai.raids.size(), world.kills, world.losses])
	print("PLAYTEST music  ", MusicManager.transitions.size(), " transitions  last ", MusicManager.transitions.slice(-3), "  state ", MusicManager.state)
	print("PLAYTEST audio hooks  ", MusicManager.summary())
	var outcome := tracker.outcome if tracker.outcome != "" else "timeout"
	print("PLAYTEST RESULT mission %d %s at t=%d" % [id, outcome, int(world.elapsed)])
	if args.has("capture-final"):
		rig.input_enabled = false
		var army := _fighters()
		var camps: Array = mission.get("enemy", {}).get("camps", [])
		if not camps.is_empty():
			# frame the fallen enemy seat with the army standing in it
			var ct := Vector2i(int(camps[0]["tile"][0]), int(camps[0]["tile"][1]))
			var cp := world.tile_center(ct)
			rig.focus = Vector3(cp.x, 0, cp.z)
			for i in army.size():
				var at := world.nearest_walkable(ct + Vector2i(i % 5 - 2, i / 5 + 3), ct)
				if at.x >= 0:
					army[i].position = world.tile_center(at)
					army[i].command_stop()
		elif not army.is_empty():
			var c := _centroid(army)
			rig.focus = Vector3(c.x, 0, c.z)
		rig.tilt = deg_to_rad(38.0)
		rig.dist = 22.0
		if outcome == "victory":
			fog.reveal_all()
		fog.update_now(1.0)
		for i in 45:
			await get_tree().process_frame
		if args.has("hide-end") and hud.end_panel:
			hud.end_panel.visible = false
			for i in 5:
				await get_tree().process_frame
		var p := String(args["capture-final"])
		get_viewport().get_texture().get_image().save_png(p)
		print("CAPTURE saved ", p)
	var expected := "defeat" if args.has("kill-bearer") else "victory"
	MusicManager.quit_clean(0 if outcome == expected else 1)

# ------------------------------------------------------------------ password test
func _password_test() -> void:
	var fails := 0
	var seen := {}
	var count := CampaignManager.mission_count()
	print("PASSWORDTEST missions ", count)
	if count != 12:
		fails += 1
		print("PASSWORDTEST FAIL expected 12 missions")
	for n in range(1, count + 1):
		var pw := CampaignManager.get_password_for_mission(n)
		var rx := RegEx.create_from_string("^[A-Z]{5,8}$")
		var shape_ok := rx.search(pw) != null
		var dup := seen.has(pw)
		seen[pw] = n
		var variants := [pw, pw.to_lower(), pw.capitalize(), "  " + pw + "  ", "\t" + pw.to_lower() + "\n", " " + pw.to_upper() + " "]
		var resolved_ok := true
		for v in variants:
			if CampaignManager.resolve_password(v) != n:
				resolved_ok = false
		var mm := CampaignManager.load_mission(CampaignManager.resolve_password(pw.to_lower()))
		var loaded_ok := _password_build(mm, n)
		var ok := shape_ok and not dup and resolved_ok and loaded_ok
		if not ok:
			fails += 1
		print("PASSWORDTEST mission %02d  %-9s  shape %s  unique %s  case and spaces %s  loads cleanly %s  %s" % [n, pw, shape_ok, not dup, resolved_ok, loaded_ok, "ok" if ok else "FAIL"])
		await get_tree().process_frame
	for bad in ["", "   ", "NOPE", "THORNX", "THOR", "12", "\n", "FROG", "Shadow of the Fen"]:
		var r := CampaignManager.resolve_password(bad)
		if r != -1:
			fails += 1
		print("PASSWORDTEST invalid '%s' gives %d  %s" % [bad.strip_edges(), r, "ok" if r == -1 else "FAIL"])
	for n in [0, 13, -1, 99]:
		if CampaignManager.get_password_for_mission(n) != "":
			fails += 1
			print("PASSWORDTEST FAIL out of range mission ", n)
	print("PASSWORDTEST unique passwords ", seen.size(), " of 12")
	print("PASSWORDTEST RESULT ", "pass" if fails == 0 else "FAIL %d" % fails)
	MusicManager.quit_clean(0 if fails == 0 else 1)

func _password_build(mission_data: Dictionary, n: int) -> bool:
	if mission_data.is_empty() or int(mission_data.get("id", -1)) != n:
		return false
	var w := GameWorld.new()
	add_child(w)
	var holder := Node3D.new()
	add_child(holder)
	LevelLoader.build(w, mission_data, holder)
	var tr := ObjectiveTracker.new()
	add_child(tr)
	tr.setup(w, mission_data)
	var ok := w.w > 0 and w.count_units("any", 0) > 0 and tr.objectives.size() > 0
	tr.queue_free()
	w.queue_free()
	holder.queue_free()
	return ok

# ------------------------------------------------------------------ audio test
func _run_audiotest() -> void:
	var mm := MusicManager
	print("AUDIOTEST display ", DisplayServer.get_name(), "  headless ", mm.headless, "  buses ", AudioServer.bus_count, " ", [AudioServer.get_bus_name(0), AudioServer.get_bus_name(1), AudioServer.get_bus_name(2)])
	print("AUDIOTEST streams music ", mm._streams.keys(), "  sfx ", mm._sfx_streams.keys())
	for i in 40:
		mm.tick(0.1)
	print("AUDIOTEST after mission start  state ", mm.state, "  track ", mm.current_track(), "  vol ", snappedf(mm._active.volume_db, 0.1), " dB  playing ", mm.is_playing(mm._active))
	mm.notify_combat()
	for i in 5:
		mm.tick(0.1)
	print("AUDIOTEST mid crossfade  incoming ", snappedf(mm._active.volume_db, 0.1), " dB  outgoing ", snappedf(mm._fade_out.volume_db, 0.1), " dB")
	for i in 20:
		mm.tick(0.25)
		if i % 4 == 0:
			mm.notify_combat()
	print("AUDIOTEST in battle  state ", mm.state, "  track ", mm.current_track())
	for i in 60:
		mm.tick(0.25)
	print("AUDIOTEST 15s after the last blow  state ", mm.state, "  track ", mm.current_track())
	for k in mm.SFX.keys():
		mm.play_sfx(k)
	print("AUDIOTEST sfx played ", mm.sfx_played.size(), " of ", mm.SFX.size())
	mm.toggle_mute()
	var muted_now := AudioServer.is_bus_mute(0)
	mm.toggle_mute()
	print("AUDIOTEST mute toggle  muted ", muted_now, " then ", AudioServer.is_bus_mute(0))
	mm.play_stinger(true)
	for i in 30:
		mm.tick(0.1)
	print("AUDIOTEST victory  state ", mm.state, "  stinger playing ", mm.is_playing(mm.stinger), "  music track '", mm.current_track(), "'")
	for t in mm.transitions:
		print("AUDIOTEST transition ", t)
	MusicManager.quit_clean(0)

# ------------------------------------------------------------------ check every mission
func _check_all() -> void:
	var ok := 0
	for n in range(1, CampaignManager.mission_count() + 1):
		var m := CampaignManager.load_mission(n)
		if m.is_empty():
			print("CHECK mission %d FAILED to parse" % n)
			continue
		var w := GameWorld.new()
		add_child(w)
		var holder := Node3D.new()
		add_child(holder)
		LevelLoader.build(w, m, holder)
		var tr := ObjectiveTracker.new()
		add_child(tr)
		tr.setup(w, m)
		var unsupported: Array = []
		for o in m.get("objectives", []):
			if not ObjectiveTracker.SUPPORTED.has(String(o["type"])):
				unsupported.append(o["type"])
		print("CHECK mission %02d %s  map %dx%d  trees %d  mines %d  player units %d  enemy units %d  enemy buildings %d  objectives %d  unsupported %s" % [n, m.get("title"), w.w, w.h, w.trees.size(), w.mines.size(), w.count_units("any", 0), w.count_units("any", 1), w.count_buildings("any", 1, false), m.get("objectives", []).size(), unsupported])
		ok += 1
		tr.queue_free()
		w.queue_free()
		holder.queue_free()
		await get_tree().process_frame
	print("CHECK RESULT %d of %d missions built" % [ok, CampaignManager.mission_count()])
	MusicManager.quit_clean(0 if ok == CampaignManager.mission_count() else 1)


## Debug tool, prints whether every objective target can be walked to from the Keep or the army
func _reach_probe() -> void:
	var start_t := _home_tile()
	var fl := _fighters()
	if not fl.is_empty():
		start_t = world.world_to_tile(fl[0].position)
	var s := world.nearest_walkable(start_t, start_t, 6)
	var seen := {}
	var q: Array = [s]
	seen[s] = true
	while not q.is_empty():
		var t: Vector2i = q.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + d
			if world.in_bounds(n) and not seen.has(n) and world.is_walkable(n):
				seen[n] = true
				q.append(n)
	var total := 0
	for y in world.h:
		for x in world.w:
			if world.is_walkable(Vector2i(x, y)):
				total += 1
	print("REACH mission %d start %s reachable tiles %d of %d walkable" % [int(mission.get("id", 0)), str(s), seen.size(), total])
	var near_ok = func(r: Rect2i) -> bool:
		for y in range(r.position.y - 1, r.end.y + 1):
			for x in range(r.position.x - 1, r.end.x + 1):
				if seen.has(Vector2i(x, y)):
					return true
		return false
	for b in world.buildings:
		if b.alive and b.team != Defs.TEAM_PLAYER:
			print("REACH  %s at %s  %s" % [b.display_name(), str(b.origin), "reachable" if near_ok.call(world.rect_of(b)) else "UNREACHABLE"])
	for m in world.mines:
		print("REACH  mine at %s  %s" % [str(world.rect_of(m).position), "reachable" if near_ok.call(world.rect_of(m)) else "UNREACHABLE"])
	for u in world.units:
		if u.alive and (u.captive or u.team == 1):
			var ut := world.world_to_tile(u.position)
			if u.captive or not seen.has(ut):
				print("REACH  %s%s at %s  %s" % ["captive " if u.captive else "", u.display_name(), str(ut), "reachable" if near_ok.call(Rect2i(ut, Vector2i.ONE)) else "UNREACHABLE"])
	for b in world.buildings:
		if b.alive and b.team != Defs.TEAM_PLAYER and not near_ok.call(world.rect_of(b)):
			var st: Vector2i = world.nearest_walkable(b.origin, b.origin, 6)
			var prev := {st: st}
			var bq: Array = [st]
			var hit := Vector2i(-1, -1)
			while not bq.is_empty() and hit.x < 0:
				var t: Vector2i = bq.pop_front()
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = t + d
					if world.in_bounds(n) and not prev.has(n):
						prev[n] = t
						if seen.has(n):
							hit = n
							break
						bq.append(n)
			var gap: Array = []
			var cur := hit
			while cur != st and cur.x >= 0:
				if not world.is_walkable(cur):
					gap.append("%s type %d blocked %d" % [str(cur), world.tile_type(cur), world.blocked[world.idx(cur)]])
				cur = prev[cur]
			print("REACH  shortest gap to %s  %s" % [b.display_name(), ", ".join(gap)])
	for o in tracker.objectives:
		if o.has("area"):
			var a: Array = o["area"]
			print("REACH  area %s  %s" % [str(a), "reachable" if near_ok.call(Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))) else "UNREACHABLE"])
	MusicManager.quit_clean(0)
