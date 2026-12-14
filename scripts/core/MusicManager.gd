extends Node
## Shadow of the Fen audio director (autoload "MusicManager").
## Two music players crossfade between exploration ambience and combat, a third plays the
## victory or defeat stinger and a small round robin pool plays sound effects on the SFX bus.
## Works silently and without errors on the headless dummy audio driver, where it still tracks
## state and counts every hook so the automated playtest can confirm audio fires.

const MUSIC_DIR := "res://assets/audio/music/"
const SFX_DIR := "res://assets/audio/sfx/"
const CROSSFADE_TIME := 2.5
const COMBAT_HOLD := 8.0
const SETTINGS_PATH := "user://audio_settings.cfg"
const SILENT_DB := -60.0

## Track name -> [path, volume offset dB]
const TRACKS := {
	"ambient_cathedral_forest": ["ambient/ambient_cathedral_forest.ogg", -3.0],
	"ambient_ancient_caverns": ["ambient/ambient_ancient_caverns.ogg", -5.0],
	"combat_darkness_march": ["combat/combat_darkness_march.ogg", -5.0],
	"stinger_victory": ["stingers/stinger_victory.wav", -3.0],
	"stinger_defeat": ["stingers/stinger_defeat.wav", -3.0],
}
const AMBIENT_ORDER := ["ambient_cathedral_forest", "ambient_ancient_caverns"]
const COMBAT_ORDER := ["combat_darkness_march"]

## SFX name -> [path, volume dB, minimum gap seconds, pitch jitter]
const SFX := {
	"ui_click": ["ui/ui_click.wav", -8.0, 0.04, 0.03],
	"unit_select": ["units/unit_select.wav", -9.0, 0.12, 0.04],
	"command_confirm": ["units/command_confirm.wav", -8.0, 0.1, 0.05],
	"building_placed": ["buildings/building_placed.wav", -6.0, 0.15, 0.04],
	"building_complete": ["buildings/building_placed.wav", -7.0, 0.2, 0.0],
	"unit_trained": ["buildings/unit_trained.wav", -8.0, 0.3, 0.0],
	"sword_hit": ["units/sword_hit.wav", -11.0, 0.09, 0.08],
	"gold_mined": ["units/gold_mined.wav", -13.0, 0.25, 0.06],
	"wood_chop": ["units/wood_chop.wav", -12.0, 0.2, 0.08],
	"raid_horn": ["ambience/raid_horn.wav", -7.0, 6.0, 0.0],
}
const SFX_PITCH := {"building_complete": 0.82}
const SFX_POOL := 8

signal mute_changed(muted: bool)

var music_a: AudioStreamPlayer
var music_b: AudioStreamPlayer
var stinger: AudioStreamPlayer
var sfx_pool: Array = []
var _sfx_next := 0
var _streams: Dictionary = {}
var _sfx_streams: Dictionary = {}
var _sfx_last: Dictionary = {}
var _active: AudioStreamPlayer
var _active_track := ""
var _fade_out: AudioStreamPlayer
var _fade_t := 1.0
var _fade_len := CROSSFADE_TIME
var _fade_from_db := SILENT_DB
var state := "silent"            # silent, ambient, combat, ended
var combat_hold := 0.0
var _ambient_i := 0
var _clock := 0.0
var muted := false
var music_volume := 0.8
var sfx_volume := 0.9
var headless := false
var hook_counts: Dictionary = {}
var sfx_played: Dictionary = {}
var transitions: Array = []

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

var ready_ms := 0.0
var _prewarm: Array = []
var _prewarm_wait := 0

## Returns a music stream, loading it on first use
func _stream_for(k: String) -> AudioStream:
	if _streams.has(k):
		return _streams[k]
	if not TRACKS.has(k):
		return null
	var s := _load(MUSIC_DIR + String(TRACKS[k][0]))
	if s:
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = not String(k).begins_with("stinger")
		_streams[k] = s
	return s

func _ready() -> void:
	var t_ready := Time.get_ticks_usec()
	headless = DisplayServer.get_name() == "headless"
	_ensure_buses()
	music_a = _player("MusicA", "Music")
	music_b = _player("MusicB", "Music")
	stinger = _player("Stinger", "Music")
	for i in SFX_POOL:
		sfx_pool.append(_player("Sfx%d" % i, "SFX"))
	_active = music_a
	_fade_out = music_b
	# Music is loaded the first time it is needed (see _stream_for) so the game reaches the title screen
	# without decoding about 15 MB of audio up front. The rest is warmed up a little at a time afterwards.
	_prewarm = TRACKS.keys()
	if headless:
		# Automated runs report on every stream, so load them all up front as before
		for k in TRACKS.keys():
			_stream_for(String(k))
		_prewarm.clear()
	for k in SFX.keys():
		var s2 := _load(SFX_DIR + String(SFX[k][0]))
		if s2:
			_sfx_streams[k] = s2
	_load_settings()
	_apply_volumes()
	get_tree().auto_accept_quit = false
	ready_ms = float(Time.get_ticks_usec() - t_ready) / 1000.0

## Release every playback and stream so the engine shuts down with nothing leaked
func release_all() -> void:
	state = "silent"
	for p in [music_a, music_b, stinger] + sfx_pool:
		if is_instance_valid(p):
			_stop(p)
			p.stream = null
	_streams.clear()
	_sfx_streams.clear()
	LowPolyMeshFactory.free_templates()

## Quits cleanly. The audio server frees stopped playbacks on its own thread, so give it a moment first.
func quit_clean(code: int = 0) -> void:
	release_all()
	await get_tree().create_timer(0.1 if headless else 0.4, true, false, true).timeout
	get_tree().quit(code)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_clean(0)

## On the headless dummy driver playback is tracked virtually, so automated runs exercise every
## code path without leaving audio server playbacks behind when the engine is told to quit.
func _play(p: AudioStreamPlayer) -> void:
	if headless:
		p.set_meta("virtual_playing", true)
	else:
		p.play()

func _stop(p: AudioStreamPlayer) -> void:
	p.set_meta("virtual_playing", false)
	if p.playing:
		p.stop()

func is_playing(p: AudioStreamPlayer) -> bool:
	return p.playing or bool(p.get_meta("virtual_playing", false))

func _player(n: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = n
	p.bus = bus
	p.volume_db = SILENT_DB
	add_child(p)
	return p

func _load(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		print("MusicManager missing audio file ", path)
		return null
	return load(path) as AudioStream

func _ensure_buses() -> void:
	for n in ["Music", "SFX"]:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, "Master")

func _count(k: String) -> void:
	hook_counts[k] = int(hook_counts.get(k, 0)) + 1

# ------------------------------------------------------------------ music
## Called once a mission scene is built. Starts the exploration ambience on a loop.
func start_mission(mission_id: int = 1) -> void:
	_count("start_mission")
	_stop(stinger)
	_ambient_i = (mission_id + 1) % AMBIENT_ORDER.size()
	state = "ambient"
	combat_hold = 0.0
	_crossfade_to(AMBIENT_ORDER[_ambient_i], 1.5)

## Called whenever player units trade blows. Keeps combat music alive for COMBAT_HOLD seconds.
func notify_combat() -> void:
	_count("combat")
	if state == "ended" or state == "silent" or state == "menu":
		return
	combat_hold = COMBAT_HOLD
	if state != "combat":
		state = "combat"
		_crossfade_to(COMBAT_ORDER[0], 1.2)

func play_stinger(won: bool) -> void:
	_count("stinger_victory" if won else "stinger_defeat")
	state = "ended"
	_crossfade_to("", 1.5)
	var k := "stinger_victory" if won else "stinger_defeat"
	if _stream_for(k):
		stinger.stream = _streams[k]
		stinger.volume_db = float(TRACKS[k][1])
		_play(stinger)
	transitions.append("%.1fs stinger %s" % [_clock, k])

## Calm looping music for the title screen. Combat can never interrupt it.
func play_menu() -> void:
	_count("menu")
	_stop(stinger)
	combat_hold = 0.0
	state = "menu"
	_crossfade_to(AMBIENT_ORDER[0], 2.0)

func stop_music() -> void:
	state = "silent"
	_crossfade_to("", 1.0)
	_stop(stinger)

func _crossfade_to(track: String, time: float = CROSSFADE_TIME) -> void:
	if track == _active_track and track != "":
		return
	transitions.append("%.1fs %s -> %s" % [_clock, _active_track if _active_track != "" else "silence", track if track != "" else "silence"])
	# The playing track becomes the fading out track and the spare player takes the new one
	var old := _active
	_active = _fade_out
	_fade_out = old
	_fade_from_db = _fade_out.volume_db
	_stop(_active)
	_active_track = track
	if track != "" and _stream_for(track):
		_active.stream = _streams[track]
		_active.volume_db = SILENT_DB
		_play(_active)
	_fade_t = 0.0
	_fade_len = maxf(time, 0.05)


func _process(delta: float) -> void:
	tick(delta)
	# Warm the remaining tracks one at a time, a few seconds apart, so no single frame pays for all of them
	if not _prewarm.is_empty() and state != "silent" and not headless:
		_prewarm_wait += 1
		if _prewarm_wait >= 180:
			_prewarm_wait = 0
			_stream_for(String(_prewarm.pop_front()))

## Advances fades and the combat timer. The automated playtest calls this directly with game time.
func tick(dt: float) -> void:
	_clock += dt
	if _fade_t < 1.0:
		_fade_t = minf(1.0, _fade_t + dt / _fade_len)
		var target := _track_db(_active_track)
		# Equal power style curve, linear in amplitude
		var a_in := sin(_fade_t * PI * 0.5)
		var a_out := cos(_fade_t * PI * 0.5) * db_to_linear(_fade_from_db)
		_active.volume_db = linear_to_db(maxf(a_in * db_to_linear(target), 0.001))
		_fade_out.volume_db = linear_to_db(maxf(a_out, 0.001))
		if _fade_t >= 1.0:
			_stop(_fade_out)
			_fade_out.volume_db = SILENT_DB
	if state == "combat":
		combat_hold -= dt
		if combat_hold <= 0.0:
			state = "ambient"
			_ambient_i = (_ambient_i + 1) % AMBIENT_ORDER.size()
			_crossfade_to(AMBIENT_ORDER[_ambient_i], CROSSFADE_TIME + 1.0)

func _track_db(track: String) -> float:
	if track == "" or not TRACKS.has(track):
		return SILENT_DB
	return float(TRACKS[track][1])

func current_track() -> String:
	return _active_track

# ------------------------------------------------------------------ sound effects
func play_sfx(sfx_name: String, pitch: float = 1.0) -> void:
	_count("sfx_" + sfx_name)
	if not SFX.has(sfx_name) or not _sfx_streams.has(sfx_name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	var gap := float(SFX[sfx_name][2])
	if now - float(_sfx_last.get(sfx_name, -100.0)) < gap:
		return
	_sfx_last[sfx_name] = now
	sfx_played[sfx_name] = int(sfx_played.get(sfx_name, 0)) + 1
	if muted:
		return
	var p: AudioStreamPlayer = sfx_pool[_sfx_next]
	_sfx_next = (_sfx_next + 1) % sfx_pool.size()
	var jitter := float(SFX[sfx_name][3])
	p.stream = _sfx_streams[sfx_name]
	p.volume_db = float(SFX[sfx_name][1])
	p.pitch_scale = pitch * float(SFX_PITCH.get(sfx_name, 1.0)) * (1.0 + randf_range(-jitter, jitter))
	_play(p)

# ------------------------------------------------------------------ volume and mute
func toggle_mute() -> bool:
	set_muted(not muted)
	return muted

func set_muted(m: bool) -> void:
	muted = m
	_apply_volumes()
	_save_settings()
	mute_changed.emit(muted)

func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()
	_save_settings()

func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()
	_save_settings()

func _apply_volumes() -> void:
	var master := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(master, muted)
	var mi := AudioServer.get_bus_index("Music")
	if mi >= 0:
		AudioServer.set_bus_volume_db(mi, linear_to_db(maxf(music_volume, 0.0001)) - 2.0)
	var si := AudioServer.get_bus_index("SFX")
	if si >= 0:
		AudioServer.set_bus_volume_db(si, linear_to_db(maxf(sfx_volume, 0.0001)))

func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		muted = bool(cf.get_value("audio", "muted", false))
		music_volume = float(cf.get_value("audio", "music", music_volume))
		sfx_volume = float(cf.get_value("audio", "sfx", sfx_volume))

func _save_settings() -> void:
	if headless:
		return
	var cf := ConfigFile.new()
	cf.set_value("audio", "muted", muted)
	cf.set_value("audio", "music", music_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.save(SETTINGS_PATH)

func summary() -> String:
	var keys := hook_counts.keys()
	keys.sort()
	var parts: Array = []
	for k in keys:
		parts.append("%s %d" % [k, int(hook_counts[k])])
	return "  ".join(parts)
