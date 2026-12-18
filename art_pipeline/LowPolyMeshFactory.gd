class_name LowPolyMeshFactory
extends RefCounted
## Procedural low poly prefab factory for Shadow of the Fen.
## Every prefab is built from a handful of flat shaded primitives that share the dusk surface shader,
## pixel textures from PixelTextureFactory and lights from the DuskPalette, so any new mission
## automatically inherits the same retro dark fantasy look.
## To swap in a hand made Blender model, drop a .glb in res://art_pipeline/models/ named after the
## prefab key (for example homestead.glb) and LevelLoader will use it instead. See PIPELINE.md.

const SURFACE_SHADER := preload("res://art_pipeline/shaders/dusk_surface.gdshader")
const MODEL_DIR := "res://art_pipeline/models/"

static var _mat_cache: Dictionary = {}
static var _fow_materials: Array = []
static var fow_texture: Texture2D = null
static var fow_world_size := Vector2(128, 128)
static var fow_enabled := 1.0

## Every dusk and water ShaderMaterial registers here so the fog of war texture reaches all of them.
static func register_fow(m: ShaderMaterial) -> void:
	_fow_materials.append(m)
	_apply_fow(m)

static func _apply_fow(m: ShaderMaterial) -> void:
	if fow_texture:
		m.set_shader_parameter("fow_tex", fow_texture)
	m.set_shader_parameter("fow_world_size", fow_world_size)
	m.set_shader_parameter("fow_enabled", fow_enabled)

static func set_fow(tex: Texture2D, world_size: Vector2, on: bool) -> void:
	fow_texture = tex
	fow_world_size = world_size
	fow_enabled = 1.0 if on else 0.0
	for m in _fow_materials:
		_apply_fow(m)
static var _mesh_cache: Dictionary = {}

# -----------------------------------------------------------------------------
# Materials
# -----------------------------------------------------------------------------
static func mat(tex_key: String, tint: Color = Color.WHITE, uv_scale: Vector2 = Vector2.ONE, emission: Color = Color.BLACK, energy: float = 0.0, rim: Color = Color.BLACK, rim_strength: float = 0.0, pulse: float = 0.0, fow: bool = true) -> ShaderMaterial:
	var key := "%s|%s|%s|%s|%s|%s|%s|%s|%s" % [tex_key, tint.to_html(), uv_scale, emission.to_html(), energy, rim.to_html(), rim_strength, pulse, fow]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = SURFACE_SHADER
	if tex_key == "":
		m.set_shader_parameter("use_texture", false)
	else:
		m.set_shader_parameter("use_texture", true)
		m.set_shader_parameter("albedo_tex", PixelTextureFactory.texture(tex_key))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("uv_scale", uv_scale)
	m.set_shader_parameter("emission_color", emission)
	m.set_shader_parameter("emission_energy", energy)
	m.set_shader_parameter("emission_pulse", pulse)
	m.set_shader_parameter("rim_color", rim)
	m.set_shader_parameter("rim_strength", rim_strength)
	m.set_shader_parameter("fow_affected", fow)
	register_fow(m)
	_mat_cache[key] = m
	return m

static func glow(color: Color, energy: float = 2.5, pulse: float = 0.0) -> ShaderMaterial:
	return mat("", color, Vector2.ONE, color, energy, Color.BLACK, 0.0, pulse)

# -----------------------------------------------------------------------------
# Geometry helpers (flat shaded, outward facing via a centre hint)
# -----------------------------------------------------------------------------
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, center: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	var mid := (a + b + c) / 3.0
	if n.dot(mid - center) < 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
		n = -n
	st.set_normal(n)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(uc)
	st.add_vertex(c)

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, center: Vector3) -> void:
	tri(st, a, b, c, ua, ub, uc, center)
	tri(st, a, c, d, ua, uc, ud, center)

static func add_box(st: SurfaceTool, xf: Transform3D, size: Vector3, uvd: float = 0.5) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var c := xf * Vector3.ZERO
	var p := [
		Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz),
		Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)]
	var faces := [[0, 1, 2, 3, "xy"], [4, 5, 6, 7, "xy"], [0, 4, 7, 3, "zy"], [1, 5, 6, 2, "zy"], [3, 2, 6, 7, "xz"], [0, 1, 5, 4, "xz"]]
	for f in faces:
		var pts: Array = []
		var uvs: Array = []
		for i in 4:
			var v: Vector3 = p[f[i]]
			pts.append(xf * v)
			match f[4]:
				"xy":
					uvs.append(Vector2(v.x + hx, hy - v.y) * uvd)
				"zy":
					uvs.append(Vector2(v.z + hz, hy - v.y) * uvd)
				_:
					uvs.append(Vector2(v.x + hx, v.z + hz) * uvd)
		quad(st, pts[0], pts[1], pts[2], pts[3], uvs[0], uvs[1], uvs[2], uvs[3], c)

static func add_cylinder(st: SurfaceTool, xf: Transform3D, rb: float, rt: float, h: float, sides: int, uvd: float = 0.5, caps: bool = true) -> void:
	var center := xf * Vector3(0, h * 0.5, 0)
	var circ := TAU * maxf(rb, 0.1)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var b0 := Vector3(cos(a0) * rb, 0, sin(a0) * rb)
		var b1 := Vector3(cos(a1) * rb, 0, sin(a1) * rb)
		var t0 := Vector3(cos(a0) * rt, h, sin(a0) * rt)
		var t1 := Vector3(cos(a1) * rt, h, sin(a1) * rt)
		var u0 := float(i) / sides * circ * uvd
		var u1 := float(i + 1) / sides * circ * uvd
		if rt <= 0.001:
			tri(st, xf * b0, xf * b1, xf * Vector3(0, h, 0), Vector2(u0, h * uvd), Vector2(u1, h * uvd), Vector2((u0 + u1) * 0.5, 0), center)
		else:
			quad(st, xf * b0, xf * b1, xf * t1, xf * t0, Vector2(u0, h * uvd), Vector2(u1, h * uvd), Vector2(u1, 0), Vector2(u0, 0), center)
		if caps:
			tri(st, xf * Vector3.ZERO, xf * b0, xf * b1, Vector2(0.5, 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5), center)
			if rt > 0.001:
				tri(st, xf * Vector3(0, h, 0), xf * t0, xf * t1, Vector2(0.5, 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5), center)

static func add_roof(st: SurfaceTool, xf: Transform3D, w: float, d: float, h: float, uvd: float = 0.5) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var center := xf * Vector3(0, h * 0.3, 0)
	var a := xf * Vector3(-hw, 0, -hd)
	var b := xf * Vector3(hw, 0, -hd)
	var c := xf * Vector3(hw, 0, hd)
	var e := xf * Vector3(-hw, 0, hd)
	var r0 := xf * Vector3(-hw, h, 0)
	var r1 := xf * Vector3(hw, h, 0)
	var slope := sqrt(hd * hd + h * h) * uvd
	quad(st, a, b, r1, r0, Vector2(0, slope), Vector2(w * uvd, slope), Vector2(w * uvd, 0), Vector2(0, 0), center)
	quad(st, e, c, r1, r0, Vector2(0, slope), Vector2(w * uvd, slope), Vector2(w * uvd, 0), Vector2(0, 0), center)
	tri(st, a, e, r0, Vector2(0, h * uvd), Vector2(d * uvd, h * uvd), Vector2(hd * uvd, 0), center)
	tri(st, b, c, r1, Vector2(0, h * uvd), Vector2(d * uvd, h * uvd), Vector2(hd * uvd, 0), center)
	quad(st, a, b, c, e, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), center)

static func add_crystal(st: SurfaceTool, xf: Transform3D, r: float, h: float, sides: int = 5) -> void:
	var center := xf * Vector3(0, h * 0.4, 0)
	var top := xf * Vector3(0, h, 0)
	var bot := xf * Vector3(0, -h * 0.15, 0)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := xf * Vector3(cos(a0) * r, h * 0.35, sin(a0) * r)
		var p1 := xf * Vector3(cos(a1) * r, h * 0.35, sin(a1) * r)
		tri(st, p0, p1, top, Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0), center)
		tri(st, p0, p1, bot, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), center)

static func add_rock(st: SurfaceTool, xf: Transform3D, r: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rings := [[-0.15, 0.85], [0.35, 1.0], [0.8, 0.6]]
	var sides := 6
	var verts: Array = []
	for ring in rings:
		var row: Array = []
		for i in sides:
			var a := TAU * i / sides + rng.randf_range(-0.2, 0.2)
			var rr: float = r * ring[1] * rng.randf_range(0.8, 1.15)
			row.append(Vector3(cos(a) * rr, r * ring[0] * rng.randf_range(0.85, 1.15), sin(a) * rr))
		verts.append(row)
	var top := Vector3(rng.randf_range(-0.15, 0.15) * r, r * 1.05, rng.randf_range(-0.15, 0.15) * r)
	var center := xf * Vector3(0, r * 0.35, 0)
	for k in 2:
		for i in sides:
			var j := (i + 1) % sides
			quad(st, xf * verts[k][i], xf * verts[k][j], xf * verts[k + 1][j], xf * verts[k + 1][i], Vector2(i, k) * 0.5, Vector2(i + 1, k) * 0.5, Vector2(i + 1, k + 1) * 0.5, Vector2(i, k + 1) * 0.5, center)
	for i in sides:
		var j := (i + 1) % sides
		tri(st, xf * verts[2][i], xf * verts[2][j], xf * top, Vector2(i, 0) * 0.5, Vector2(i + 1, 0) * 0.5, Vector2(i + 0.5, 1) * 0.5, center)

static func add_ring(st: SurfaceTool, r_in: float, r_out: float, segs: int) -> void:
	var below := Vector3(0, -1, 0)
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		quad(st, Vector3(cos(a0) * r_in, 0, sin(a0) * r_in), Vector3(cos(a1) * r_in, 0, sin(a1) * r_in), Vector3(cos(a1) * r_out, 0, sin(a1) * r_out), Vector3(cos(a0) * r_out, 0, sin(a0) * r_out), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), below)

static func T(pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> Transform3D:
	var b := Basis.from_euler(rot).scaled(scl)
	return Transform3D(b, pos)

## Collects primitives per material then commits one multi surface ArrayMesh (few draw calls).
class Builder:
	var parts: Dictionary = {}
	var order: Array = []

	func st(m: Material) -> SurfaceTool:
		if not parts.has(m):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			parts[m] = s
			order.append(m)
		return parts[m]

	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for m in order:
			var s: SurfaceTool = parts[m]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.commit_to_arrays())
			mesh.surface_set_material(mesh.get_surface_count() - 1, m)
		return mesh

static func instance(mesh: Mesh, node_name: String = "Mesh") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func lantern_light(parent: Node3D, pos: Vector3, color: Color = DuskPalette.AMBER, energy: float = 1.6, light_range: float = 7.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	l.position = pos
	l.set_meta("base_energy", energy)
	l.add_to_group("dusk_lanterns")
	parent.add_child(l)
	return l

static func _glb(key: String) -> Node3D:
	var path := MODEL_DIR + key + ".glb"
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		if ps:
			return ps.instantiate()
	return null

# -----------------------------------------------------------------------------
# Environment prefabs
# -----------------------------------------------------------------------------
static func pine_mesh(variant: int) -> ArrayMesh:
	var key := "pine_%d" % variant
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var b := Builder.new()
	var bark := mat("bark", Color.WHITE, Vector2(1, 1))
	var needles := mat("needles", Color(0.85, 0.95, 1.0) if variant % 2 == 0 else Color(0.75, 0.85, 0.95))
	add_cylinder(b.st(bark), T(Vector3.ZERO), 0.2, 0.12, 1.3, 5, 1.0)
	var tiers := 3 + variant % 2
	var y := 0.75
	var r := 1.15 + 0.1 * (variant % 3)
	for i in tiers:
		add_cylinder(b.st(needles), T(Vector3(0, y, 0), Vector3(0, i * 0.5, 0)), r, 0.0, 1.55 - i * 0.12, 6, 0.6)
		y += 0.8
		r *= 0.74
	var m := b.commit()
	_mesh_cache[key] = m
	return m

static func streetlamp() -> Node3D:
	var root := Node3D.new()
	root.name = "Streetlamp"
	if not _mesh_cache.has("lamp"):
		var b := Builder.new()
		var iron := mat("metal", Color(0.6, 0.6, 0.7))
		add_cylinder(b.st(iron), T(Vector3.ZERO), 0.12, 0.06, 2.6, 6, 1.0)
		add_box(b.st(iron), T(Vector3(0.22, 2.55, 0)), Vector3(0.5, 0.06, 0.06))
		add_box(b.st(iron), T(Vector3(0.42, 2.3, 0)), Vector3(0.32, 0.06, 0.32))
		add_box(b.st(iron), T(Vector3(0.42, 2.0, 0)), Vector3(0.3, 0.05, 0.3))
		add_box(b.st(glow(DuskPalette.AMBER, 4.2, 0.08)), T(Vector3(0.42, 2.15, 0)), Vector3(0.22, 0.26, 0.22))
		_mesh_cache["lamp"] = b.commit()
	root.add_child(instance(_mesh_cache["lamp"]))
	# Warmer, wider amber pool on the cobbles
	var l := lantern_light(root, Vector3(0.42, 2.0, 0), DuskPalette.AMBER_DEEP.lerp(DuskPalette.AMBER, 0.55), 8.0, 9.0)
	l.omni_attenuation = 1.4
	return root

## Stone footed iron fire basket with a warm amber blaze, used around Mirekin seats such as the Citadel
static func brazier() -> Node3D:
	var root := Node3D.new()
	root.name = "Brazier"
	if not _mesh_cache.has("brazier"):
		var b := Builder.new()
		var stone := mat("stone_bricks", Color(0.55, 0.52, 0.6))
		var iron := mat("metal", Color(0.45, 0.42, 0.5))
		add_cylinder(b.st(stone), T(Vector3.ZERO), 0.42, 0.34, 0.35, 6, 1.0)
		add_cylinder(b.st(iron), T(Vector3(0, 0.35, 0)), 0.1, 0.08, 0.75, 5, 1.0)
		add_cylinder(b.st(iron), T(Vector3(0, 1.05, 0)), 0.18, 0.46, 0.3, 7, 1.0)
		add_crystal(b.st(glow(DuskPalette.AMBER, 5.0, 0.1)), T(Vector3(0, 1.3, 0)), 0.3, 0.6, 5)
		add_crystal(b.st(glow(DuskPalette.AMBER_DEEP, 4.0, 0.1)), T(Vector3(0.12, 1.28, 0.08), Vector3(0, 0.6, 0.2)), 0.18, 0.45, 4)
		_mesh_cache["brazier"] = b.commit()
	root.add_child(instance(_mesh_cache["brazier"]))
	var l := lantern_light(root, Vector3(0, 1.7, 0), DuskPalette.AMBER_DEEP.lerp(DuskPalette.AMBER, 0.4), 11.0, 13.0)
	l.omni_attenuation = 1.3
	return root

static func bridge_tile(along_x: bool) -> Node3D:
	var key := "bridge_%s" % along_x
	if not _mesh_cache.has(key):
		var b := Builder.new()
		var planks := mat("planks", Color.WHITE, Vector2(1, 1))
		var dark := mat("planks", Color(0.55, 0.5, 0.5))
		var rot := Vector3.ZERO if along_x else Vector3(0, PI * 0.5, 0)
		var xf := T(Vector3.ZERO, rot)
		add_box(b.st(planks), xf * T(Vector3(0, -0.1, 0)), Vector3(2.02, 0.2, 2.0))
		for s in [-1.0, 1.0]:
			add_box(b.st(dark), xf * T(Vector3(0, 0.55, s * 0.95)), Vector3(2.0, 0.08, 0.1))
			add_box(b.st(dark), xf * T(Vector3(-0.85, 0.27, s * 0.95)), Vector3(0.12, 0.55, 0.12))
			add_box(b.st(dark), xf * T(Vector3(0.85, 0.27, s * 0.95)), Vector3(0.12, 0.55, 0.12))
			add_box(b.st(dark), xf * T(Vector3(0, -0.8, s * 0.7)), Vector3(0.18, 1.4, 0.18))
		_mesh_cache[key] = b.commit()
	var root := Node3D.new()
	root.add_child(instance(_mesh_cache[key]))
	return root

static func moonstone_mine() -> Node3D:
	var custom := _glb("mine")
	if custom:
		return custom
	var root := Node3D.new()
	root.name = "MoonstoneVein"
	if not _mesh_cache.has("mine"):
		var b := Builder.new()
		var rock := mat("rock", Color(0.9, 0.85, 1.0))
		var wood := mat("planks", Color(0.8, 0.75, 0.7))
		var emerald := mat("crystal", Color(0.8, 1.0, 0.9), Vector2.ONE, DuskPalette.EMERALD, 2.2, Color.BLACK, 0.0, 0.25)
		var gold := mat("", DuskPalette.GOLD, Vector2.ONE, DuskPalette.GOLD, 1.8, Color.BLACK, 0.0, 0.2)
		var black := mat("", Color(0.01, 0.01, 0.02))
		add_rock(b.st(rock), T(Vector3(0, 0, -0.6)), 2.3, 3)
		add_rock(b.st(rock), T(Vector3(-1.9, 0, 0.4)), 1.4, 5)
		add_rock(b.st(rock), T(Vector3(1.9, 0, 0.2)), 1.5, 7)
		add_rock(b.st(rock), T(Vector3(1.2, 0, 1.9)), 0.8, 9)
		add_box(b.st(black), T(Vector3(0, 0.75, 1.15)), Vector3(1.3, 1.5, 0.3))
		add_box(b.st(wood), T(Vector3(-0.8, 0.85, 1.35)), Vector3(0.22, 1.7, 0.22))
		add_box(b.st(wood), T(Vector3(0.8, 0.85, 1.35)), Vector3(0.22, 1.7, 0.22))
		add_box(b.st(wood), T(Vector3(0, 1.75, 1.35)), Vector3(2.0, 0.24, 0.26))
		var spots := [Vector3(-1.4, 1.2, 0.9), Vector3(1.5, 1.4, 1.0), Vector3(0.6, 2.4, 0.2), Vector3(-0.7, 2.2, 0.1), Vector3(2.2, 0.6, 1.2), Vector3(-2.3, 0.5, 1.2), Vector3(0.1, 2.8, -0.8), Vector3(1.4, 0.3, 2.3)]
		for i in spots.size():
			var m := emerald if i % 3 != 1 else gold
			add_crystal(b.st(m), T(spots[i], Vector3(0.4 * sin(i * 1.7), i, 0.4 * cos(i * 2.3))), 0.22 + 0.05 * (i % 3), 0.9 + 0.2 * (i % 2))
		_mesh_cache["mine"] = b.commit()
	root.add_child(instance(_mesh_cache["mine"]))
	lantern_light(root, Vector3(0, 1.6, 2.0), DuskPalette.EMERALD, 1.8, 9.0)
	lantern_light(root, Vector3(1.2, 2.6, 0.6), DuskPalette.GOLD, 0.9, 5.0)
	return root

# -----------------------------------------------------------------------------
# Buildings
# -----------------------------------------------------------------------------
static func building_model(kind: String, team: int) -> Node3D:
	var custom := _glb(kind)
	if custom:
		return custom
	match kind:
		"keep":
			return _keep(team)
		"homestead":
			return _homestead(team)
		"watchhouse":
			return _watchhouse(team)
		"mire_hut":
			return _mire_hut()
		"mire_totem":
			return _mire_totem()
		"mire_stronghold":
			return _mire_stronghold()
	var root := Node3D.new()
	var b := Builder.new()
	add_box(b.st(mat("stone_bricks")), T(Vector3(0, 1, 0)), Vector3(3, 2, 3))
	root.add_child(instance(b.commit()))
	return root

static func _keep(team: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Keep"
	var b := Builder.new()
	var stone := mat("stone_bricks", Color(0.95, 0.92, 1.0))
	var stone_dark := mat("stone_bricks", Color(0.7, 0.68, 0.8))
	var slate := mat("shingles")
	var wood := mat("planks", Color(0.7, 0.6, 0.55))
	var win := glow(DuskPalette.WINDOW_GLOW, 2.8, 0.06)
	var banner := mat("cloth", DuskPalette.team_color(team), Vector2.ONE, DuskPalette.team_color(team), 0.35)
	var iron := mat("metal")
	add_box(b.st(stone_dark), T(Vector3(0, 0.2, 0)), Vector3(5.8, 0.4, 5.8))
	add_box(b.st(stone), T(Vector3(0, 2.0, 0)), Vector3(4.2, 3.2, 3.6))
	add_roof(b.st(slate), T(Vector3(0, 3.6, 0)), 4.7, 4.1, 1.8)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_cylinder(b.st(stone), T(Vector3(sx * 2.3, 0.4, sz * 2.2)), 0.75, 0.68, 4.4, 6, 0.7)
			add_cylinder(b.st(slate), T(Vector3(sx * 2.3, 4.8, sz * 2.2)), 1.0, 0.0, 2.0, 6, 0.7)
			add_box(b.st(win), T(Vector3(sx * 2.3, 3.4, sz * 2.2 + sz * 0.72)), Vector3(0.22, 0.45, 0.06))
	add_box(b.st(stone), T(Vector3(0.3, 4.9, -0.4)), Vector3(2.0, 2.6, 2.0))
	add_cylinder(b.st(slate), T(Vector3(0.3, 6.2, -0.4), Vector3(0, PI * 0.25, 0)), 1.65, 0.0, 2.4, 4, 0.6)
	add_box(b.st(win), T(Vector3(0.3, 5.2, 0.62)), Vector3(0.4, 0.7, 0.06))
	add_box(b.st(win), T(Vector3(1.32, 5.2, -0.4)), Vector3(0.06, 0.7, 0.4))
	for x in [-1.3, 1.3]:
		add_box(b.st(win), T(Vector3(x, 2.4, 1.82)), Vector3(0.38, 0.75, 0.06))
		add_box(b.st(win), T(Vector3(x, 2.4, -1.82)), Vector3(0.38, 0.75, 0.06))
	add_box(b.st(win), T(Vector3(2.12, 2.4, 0)), Vector3(0.06, 0.75, 0.5))
	add_box(b.st(win), T(Vector3(-2.12, 2.4, 0)), Vector3(0.06, 0.75, 0.5))
	add_box(b.st(wood), T(Vector3(0, 1.25, 1.84)), Vector3(1.1, 1.7, 0.12))
	add_box(b.st(glow(DuskPalette.AMBER_DEEP, 1.2)), T(Vector3(0, 1.15, 1.83)), Vector3(0.9, 1.4, 0.06))
	for x in [-1.3, 1.3]:
		add_box(b.st(banner), T(Vector3(x, 3.0, 1.86)), Vector3(0.6, 1.3, 0.05))
	for x in [-1.7, 1.7]:
		add_cylinder(b.st(iron), T(Vector3(x, 0.4, 3.0)), 0.09, 0.06, 1.7, 6)
		add_box(b.st(glow(DuskPalette.AMBER, 3.0, 0.1)), T(Vector3(x, 2.2, 3.0)), Vector3(0.28, 0.32, 0.28))
		add_box(b.st(iron), T(Vector3(x, 2.4, 3.0)), Vector3(0.36, 0.06, 0.36))
	root.add_child(instance(b.commit()))
	lantern_light(root, Vector3(-1.7, 2.2, 3.1), DuskPalette.AMBER, 1.8, 8.0)
	lantern_light(root, Vector3(1.7, 2.2, 3.1), DuskPalette.AMBER, 1.8, 8.0)
	lantern_light(root, Vector3(0, 5.4, 1.4), DuskPalette.WINDOW_GLOW, 0.9, 6.0)
	return root

static func _homestead(team: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Homestead"
	var key := "homestead_%d" % team
	if not _mesh_cache.has(key):
		var b := Builder.new()
		var stone := mat("stone_bricks", Color(0.8, 0.78, 0.9))
		var wall := mat("planks", Color(0.95, 0.9, 0.85))
		var beam := mat("planks", Color(0.45, 0.38, 0.35))
		var roof := mat("thatch")
		var win := glow(DuskPalette.WINDOW_GLOW, 2.6, 0.08)
		var cloth := mat("cloth", DuskPalette.team_color(team), Vector2.ONE, DuskPalette.team_color(team), 0.3)
		add_box(b.st(stone), T(Vector3(0, 0.15, 0)), Vector3(3.2, 0.3, 2.6))
		add_box(b.st(wall), T(Vector3(0, 1.2, 0)), Vector3(3.0, 1.8, 2.4))
		for x in [-1.48, 1.48]:
			for z in [-1.18, 1.18]:
				add_box(b.st(beam), T(Vector3(x, 1.2, z)), Vector3(0.14, 1.85, 0.14))
		add_box(b.st(beam), T(Vector3(0, 2.05, 1.2)), Vector3(3.05, 0.14, 0.1))
		add_roof(b.st(roof), T(Vector3(0, 2.1, 0)), 3.6, 3.0, 1.5, 0.6)
		add_box(b.st(stone), T(Vector3(1.0, 2.6, -0.5)), Vector3(0.45, 1.6, 0.45))
		add_box(b.st(beam), T(Vector3(-0.7, 0.95, 1.22)), Vector3(0.7, 1.3, 0.06))
		add_box(b.st(win), T(Vector3(0.6, 1.4, 1.23)), Vector3(0.5, 0.5, 0.05))
		add_box(b.st(win), T(Vector3(1.52, 1.4, 0.2)), Vector3(0.05, 0.5, 0.5))
		add_box(b.st(win), T(Vector3(-1.52, 1.4, -0.3)), Vector3(0.05, 0.5, 0.5))
		add_box(b.st(win), T(Vector3(-0.3, 1.4, -1.23)), Vector3(0.5, 0.5, 0.05))
		add_box(b.st(cloth), T(Vector3(-1.2, 1.75, 1.3)), Vector3(0.3, 0.5, 0.04))
		add_box(b.st(glow(DuskPalette.AMBER, 3.0, 0.1)), T(Vector3(-1.25, 1.35, 1.45)), Vector3(0.18, 0.22, 0.18))
		_mesh_cache[key] = b.commit()
	root.add_child(instance(_mesh_cache[key]))
	lantern_light(root, Vector3(-0.3, 1.5, 2.0), DuskPalette.AMBER, 1.4, 6.0)
	return root

static func _watchhouse(team: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Watchhouse"
	var b := Builder.new()
	var stone := mat("stone_bricks")
	var wall := mat("planks", Color(0.9, 0.85, 0.85))
	var beam := mat("planks", Color(0.4, 0.34, 0.32))
	var slate := mat("shingles")
	var win := glow(DuskPalette.WINDOW_GLOW, 2.6, 0.06)
	var banner := mat("cloth", DuskPalette.team_color(team), Vector2.ONE, DuskPalette.team_color(team), 0.35)
	var iron := mat("metal")
	add_box(b.st(stone), T(Vector3(0, 1.0, 0)), Vector3(4.4, 2.0, 3.8))
	add_box(b.st(wall), T(Vector3(0, 2.85, 0)), Vector3(4.8, 1.7, 4.2))
	add_box(b.st(beam), T(Vector3(0, 2.05, 0)), Vector3(4.9, 0.16, 4.3))
	add_roof(b.st(slate), T(Vector3(0, 3.7, 0)), 5.2, 4.6, 1.9)
	add_box(b.st(stone), T(Vector3(1.6, 4.2, -1.3)), Vector3(1.5, 3.4, 1.5))
	add_box(b.st(beam), T(Vector3(1.6, 5.95, -1.3)), Vector3(1.8, 0.15, 1.8))
	add_cylinder(b.st(slate), T(Vector3(1.6, 6.6, -1.3), Vector3(0, PI * 0.25, 0)), 1.35, 0.0, 1.6, 4)
	add_box(b.st(glow(DuskPalette.AMBER, 3.4, 0.12)), T(Vector3(1.6, 6.3, -1.3)), Vector3(0.5, 0.5, 0.5))
	for x in [-1.4, 0.0, 1.4]:
		add_box(b.st(win), T(Vector3(x, 2.9, 2.12)), Vector3(0.4, 0.55, 0.05))
	add_box(b.st(win), T(Vector3(2.42, 2.9, 0.5)), Vector3(0.05, 0.55, 0.45))
	add_box(b.st(beam), T(Vector3(0, 0.9, 1.92)), Vector3(1.3, 1.8, 0.08))
	add_box(b.st(banner), T(Vector3(-1.5, 1.3, 1.94)), Vector3(0.7, 1.4, 0.05))
	add_box(b.st(banner), T(Vector3(1.5, 1.3, 1.94)), Vector3(0.7, 1.4, 0.05))
	for i in 3:
		add_box(b.st(iron), T(Vector3(-2.5, 0.8, -1.0 + i * 0.4), Vector3(0, 0, 0.15)), Vector3(0.05, 1.6, 0.05))
	root.add_child(instance(b.commit()))
	lantern_light(root, Vector3(1.6, 6.3, -0.6), DuskPalette.AMBER, 1.6, 9.0)
	lantern_light(root, Vector3(0, 2.2, 3.0), DuskPalette.AMBER, 1.3, 6.5)
	return root

static func _mire_hut() -> Node3D:
	var root := Node3D.new()
	root.name = "MireHut"
	if not _mesh_cache.has("mire_hut"):
		var b := Builder.new()
		var hide := mat("hide", Color(0.8, 0.85, 0.75))
		var sticks := mat("bark")
		var bone := mat("cloth", Color(0.75, 0.72, 0.6))
		add_cylinder(b.st(hide), T(Vector3.ZERO, Vector3(0.08, 0, 0.05)), 2.0, 0.0, 2.8, 7, 0.6)
		for i in 5:
			var a := TAU * i / 5.0
			add_cylinder(b.st(sticks), T(Vector3(cos(a) * 0.4, 2.0, sin(a) * 0.4), Vector3(cos(a) * 0.4, 0, sin(a) * 0.4)), 0.07, 0.04, 1.4, 4)
		add_box(b.st(mat("", Color(0.02, 0.03, 0.02))), T(Vector3(0, 0.55, 1.45), Vector3(-0.5, 0, 0)), Vector3(0.9, 1.1, 0.1))
		add_crystal(b.st(bone), T(Vector3(-1.4, 0, 1.4)), 0.15, 0.7, 4)
		_mesh_cache["mire_hut"] = b.commit()
	root.add_child(instance(_mesh_cache["mire_hut"]))
	root.add_child(_brazier(Vector3(1.4, 0, 1.4)))
	return root

static func _brazier(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	if not _mesh_cache.has("brazier"):
		var b := Builder.new()
		add_cylinder(b.st(mat("metal", Color(0.5, 0.55, 0.5))), T(Vector3.ZERO), 0.18, 0.35, 0.8, 6)
		add_crystal(b.st(glow(DuskPalette.NEON_GREEN, 3.5, 0.35)), T(Vector3(0, 0.8, 0)), 0.25, 0.6, 5)
		_mesh_cache["brazier"] = b.commit()
	root.add_child(instance(_mesh_cache["brazier"]))
	lantern_light(root, Vector3(0, 1.3, 0), DuskPalette.NEON_GREEN, 1.6, 7.0)
	return root

static func _mire_totem() -> Node3D:
	var root := Node3D.new()
	root.name = "MireTotem"
	var b := Builder.new()
	var wood := mat("bark", Color(0.7, 0.8, 0.7))
	var bone := mat("cloth", Color(0.7, 0.7, 0.58))
	var eyes := glow(DuskPalette.NEON_GREEN, 4.0, 0.3)
	add_cylinder(b.st(wood), T(Vector3.ZERO), 0.35, 0.25, 3.6, 5)
	add_box(b.st(bone), T(Vector3(0, 3.7, 0)), Vector3(0.8, 0.7, 0.7))
	add_cylinder(b.st(bone), T(Vector3(-0.4, 3.9, 0), Vector3(0, 0, 0.9)), 0.12, 0.0, 0.8, 4)
	add_cylinder(b.st(bone), T(Vector3(0.4, 3.9, 0), Vector3(0, 0, -0.9)), 0.12, 0.0, 0.8, 4)
	add_box(b.st(eyes), T(Vector3(-0.18, 3.75, 0.36)), Vector3(0.14, 0.1, 0.04))
	add_box(b.st(eyes), T(Vector3(0.18, 3.75, 0.36)), Vector3(0.14, 0.1, 0.04))
	root.add_child(instance(b.commit()))
	lantern_light(root, Vector3(0, 3.6, 0.9), DuskPalette.NEON_GREEN, 1.6, 8.0)
	return root

static func _mire_stronghold() -> Node3D:
	var root := Node3D.new()
	root.name = "MireStronghold"
	var b := Builder.new()
	var rock := mat("rock", Color(0.6, 0.75, 0.6))
	var hide := mat("hide")
	var spike := mat("cloth", Color(0.65, 0.62, 0.5))
	add_rock(b.st(rock), T(Vector3(0, 0, 0)), 3.2, 17)
	add_cylinder(b.st(hide), T(Vector3(0, 2.4, 0)), 2.2, 0.0, 3.2, 7)
	for i in 8:
		var a := TAU * i / 8.0
		add_cylinder(b.st(spike), T(Vector3(cos(a) * 2.9, 0.3, sin(a) * 2.9), Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5)), 0.18, 0.0, 1.6, 4)
	root.add_child(instance(b.commit()))
	root.add_child(_brazier(Vector3(2.2, 0, 2.6)))
	root.add_child(_brazier(Vector3(-2.2, 0, 2.6)))
	return root

static func scaffold(size_m: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Scaffold"
	var b := Builder.new()
	var wood := mat("planks", Color(0.75, 0.65, 0.55))
	var h := 2.4
	var hs := size_m * 0.45
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(b.st(wood), T(Vector3(sx * hs, h * 0.5, sz * hs)), Vector3(0.14, h, 0.14))
	add_box(b.st(wood), T(Vector3(0, h, hs)), Vector3(hs * 2, 0.12, 0.14))
	add_box(b.st(wood), T(Vector3(0, h, -hs)), Vector3(hs * 2, 0.12, 0.14))
	add_box(b.st(wood), T(Vector3(0, 1.0, hs), Vector3(0, 0, 0.6)), Vector3(hs * 2.2, 0.1, 0.12))
	root.add_child(instance(b.commit()))
	return root

# -----------------------------------------------------------------------------
# Units  (Model root, Body mesh, WeaponPivot, CarryGold, CarryTimber)
# -----------------------------------------------------------------------------
static var _unit_templates: Dictionary = {}

## Builds each unit model once per kind and team. Every later unit is a cheap copy of the node tree that
## shares the same meshes and materials, so raids and training no longer rebuild geometry on the main thread.
static func unit_model(kind: String, team: int) -> Node3D:
	var key := "%s|%d" % [kind, team]
	if _unit_templates.has(key):
		return (_unit_templates[key] as Node3D).duplicate()
	var fresh := _build_unit_model(kind, team)
	_unit_templates[key] = fresh.duplicate()
	return fresh

## Frees the cached template nodes (they never enter the scene tree)
static func free_templates() -> void:
	for k in _unit_templates:
		if is_instance_valid(_unit_templates[k]):
			(_unit_templates[k] as Node).free()
	_unit_templates.clear()

static func _add_legs(root: Node3D, leg_mat: Material, x_off: float, hip_y: float, leg_size: Vector3) -> void:
	var b := Builder.new()
	add_box(b.st(leg_mat), T(Vector3(0, -hip_y * 0.5, 0)), leg_size)
	var mesh := b.commit()
	var leg_l := instance(mesh, "LegL")
	leg_l.position = Vector3(-x_off, hip_y, 0)
	root.add_child(leg_l)
	var leg_r := instance(mesh, "LegR")
	leg_r.position = Vector3(x_off, hip_y, 0)
	root.add_child(leg_r)

static func _build_unit_model(kind: String, team: int) -> Node3D:
	var custom := _glb(kind)
	if custom:
		return custom
	var root := Node3D.new()
	root.name = "Model"
	var tc := DuskPalette.team_color(team)
	var body := Builder.new()
	var weapon := Builder.new()
	match kind:
		"lamplighter", "lantern_bearer":
			# Hooded robed lamplighter with a warm amber lantern hung from a crook staff, unarmoured and
			# unmistakably different from the steel clad Lantern Wardens
			var bearer := kind == "lantern_bearer"
			var robe_col := Color(0.42, 0.3, 0.55) if bearer else Color(0.55, 0.5, 0.46)
			var robe := mat("cloth", robe_col, Vector2.ONE, Color.BLACK, 0.0, tc, 0.35)
			var trim := mat("cloth", DuskPalette.AMBER.darkened(0.25), Vector2.ONE, DuskPalette.AMBER, 0.35)
			var shade := mat("", Color(0.03, 0.02, 0.05))
			var skin := mat("skin", Color.WHITE, Vector2.ONE, Color.BLACK, 0.0, tc, 0.3)
			add_cylinder(body.st(robe), T(Vector3(0, 0.0, 0)), 0.34, 0.2, 1.0, 7, 1.0)
			add_box(body.st(trim), T(Vector3(0, 0.62, 0)), Vector3(0.4, 0.07, 0.3))
			add_box(body.st(trim), T(Vector3(0, 0.3, 0.17)), Vector3(0.08, 0.6, 0.04))
			add_box(body.st(robe), T(Vector3(-0.25, 0.78, 0.04), Vector3(0.3, 0, 0.15)), Vector3(0.13, 0.42, 0.15))
			add_box(body.st(robe), T(Vector3(0.25, 0.78, 0.04), Vector3(0.3, 0, -0.15)), Vector3(0.13, 0.42, 0.15))
			add_cylinder(body.st(skin), T(Vector3(0, 1.0, 0.02)), 0.12, 0.11, 0.2, 6)
			# deep hood with a shadowed face opening
			add_cylinder(body.st(robe), T(Vector3(0, 0.95, -0.02)), 0.2, 0.05, 0.5, 6, 1.0)
			add_box(body.st(shade), T(Vector3(0, 1.06, 0.14)), Vector3(0.16, 0.14, 0.04))
			add_box(body.st(robe), T(Vector3(0, 0.62, -0.2), Vector3(-0.1, 0, 0)), Vector3(0.46, 0.8, 0.06))
			if bearer:
				add_box(body.st(trim), T(Vector3(0, 0.92, -0.08)), Vector3(0.5, 0.06, 0.34))
			# crook staff with the lantern
			add_box(weapon.st(mat("planks")), T(Vector3(0, 0.42, 0)), Vector3(0.05, 1.3, 0.05))
			add_box(weapon.st(mat("planks")), T(Vector3(0, 1.06, 0.1)), Vector3(0.05, 0.05, 0.24))
			add_box(weapon.st(mat("metal", Color(0.6, 0.6, 0.7))), T(Vector3(0, 0.98, 0.2)), Vector3(0.16, 0.04, 0.16))
			add_box(weapon.st(glow(DuskPalette.AMBER, 4.5, 0.1)), T(Vector3(0, 0.86, 0.2)), Vector3(0.13, 0.2, 0.13))
			add_box(weapon.st(mat("metal", Color(0.6, 0.6, 0.7))), T(Vector3(0, 0.74, 0.2)), Vector3(0.16, 0.04, 0.16))
			var ll := lantern_light(root, Vector3(0.34, 1.6, 0.34), DuskPalette.AMBER, 2.6 if bearer else 1.8, 4.5)
			ll.name = "LamplighterGlow"
		"villager":
			var tunic := mat("hide", Color(1.0, 0.95, 0.9), Vector2.ONE, Color.BLACK, 0.0, tc, 0.55)
			var skin := mat("skin", Color.WHITE, Vector2.ONE, Color.BLACK, 0.0, tc, 0.35)
			var dark := mat("hide", Color(0.45, 0.4, 0.45), Vector2.ONE, Color.BLACK, 0.0, tc, 0.45)
			var sash := mat("cloth", tc, Vector2.ONE, tc, 0.6)
			_add_legs(root, dark, 0.1, 0.5, Vector3(0.14, 0.5, 0.16))
			add_box(body.st(tunic), T(Vector3(0, 0.78, 0)), Vector3(0.42, 0.58, 0.28))
			add_box(body.st(sash), T(Vector3(0, 0.68, 0)), Vector3(0.45, 0.1, 0.31))
			add_box(body.st(tunic), T(Vector3(-0.28, 0.8, 0)), Vector3(0.12, 0.46, 0.14))
			add_box(body.st(tunic), T(Vector3(0.28, 0.8, 0)), Vector3(0.12, 0.46, 0.14))
			add_cylinder(body.st(skin), T(Vector3(0, 1.07, 0)), 0.15, 0.13, 0.28, 6)
			add_cylinder(body.st(dark), T(Vector3(0, 1.3, 0)), 0.22, 0.0, 0.34, 6)
			add_box(weapon.st(mat("planks")), T(Vector3(0, 0.25, 0)), Vector3(0.05, 0.62, 0.05))
			add_box(weapon.st(mat("metal")), T(Vector3(0, 0.55, 0.0)), Vector3(0.06, 0.07, 0.38))
		"warden", "lantern_bearer":
			var metal := mat("metal", Color(0.9, 0.92, 1.0), Vector2.ONE, Color.BLACK, 0.0, tc, 0.7)
			var tabard := mat("cloth", tc.darkened(0.15), Vector2.ONE, tc, 0.4, tc, 0.5)
			var dark := mat("hide", Color(0.4, 0.38, 0.45), Vector2.ONE, Color.BLACK, 0.0, tc, 0.5)
			_add_legs(root, dark, 0.12, 0.56, Vector3(0.16, 0.56, 0.18))
			add_box(body.st(metal), T(Vector3(0, 0.86, 0)), Vector3(0.5, 0.64, 0.32))
			add_box(body.st(tabard), T(Vector3(0, 0.72, 0.02)), Vector3(0.42, 0.7, 0.34))
			add_box(body.st(metal), T(Vector3(-0.32, 1.1, 0)), Vector3(0.2, 0.14, 0.3))
			add_box(body.st(metal), T(Vector3(0.32, 1.1, 0)), Vector3(0.2, 0.14, 0.3))
			add_box(body.st(metal), T(Vector3(-0.32, 0.85, 0)), Vector3(0.13, 0.45, 0.15))
			add_box(body.st(metal), T(Vector3(0.32, 0.85, 0)), Vector3(0.13, 0.45, 0.15))
			add_cylinder(body.st(metal), T(Vector3(0, 1.18, 0)), 0.17, 0.15, 0.3, 6)
			add_cylinder(body.st(metal), T(Vector3(0, 1.48, 0)), 0.16, 0.0, 0.22, 6)
			add_box(body.st(mat("", Color(0.02, 0.02, 0.03))), T(Vector3(0, 1.3, 0.15)), Vector3(0.2, 0.05, 0.04))
			add_box(body.st(glow(DuskPalette.AMBER, 3.2, 0.15)), T(Vector3(0.2, 0.6, 0.2)), Vector3(0.11, 0.14, 0.11))
			add_box(body.st(mat("cloth", tc, Vector2.ONE, tc, 0.5)), T(Vector3(-0.44, 0.85, 0.08)), Vector3(0.06, 0.55, 0.42))
			# Team coloured cloak down the back so Wardens read clearly from the command camera
			var cloak := mat("cloth", tc.darkened(0.2), Vector2.ONE, tc, 0.3, tc, 0.45)
			add_box(body.st(cloak), T(Vector3(0, 0.78, -0.22), Vector3(-0.12, 0, 0)), Vector3(0.52, 0.86, 0.06))
			add_box(body.st(cloak), T(Vector3(0, 1.16, -0.16)), Vector3(0.56, 0.1, 0.16))
			add_box(weapon.st(metal), T(Vector3(0, 0.5, 0)), Vector3(0.07, 0.8, 0.025))
			add_box(weapon.st(mat("planks")), T(Vector3(0, 0.08, 0)), Vector3(0.24, 0.05, 0.06))
		"raider", "mire_brute":
			var skin := mat("mire_skin", Color.WHITE, Vector2.ONE, Color.BLACK, 0.0, DuskPalette.NEON_GREEN, 0.5)
			var hide := mat("hide", Color(0.7, 0.7, 0.6), Vector2.ONE, Color.BLACK, 0.0, DuskPalette.NEON_GREEN, 0.3)
			var eyes := glow(DuskPalette.NEON_GREEN, 5.0, 0.2)
			var horn := mat("cloth", Color(0.6, 0.6, 0.5))
			_add_legs(root, skin, 0.14, 0.48, Vector3(0.17, 0.48, 0.2))
			add_box(body.st(hide), T(Vector3(0, 0.5, 0)), Vector3(0.5, 0.25, 0.36))
			add_box(body.st(skin), T(Vector3(0, 0.85, 0.05), Vector3(0.35, 0, 0)), Vector3(0.56, 0.58, 0.4))
			add_box(body.st(skin), T(Vector3(-0.36, 0.72, 0.12)), Vector3(0.15, 0.6, 0.17))
			add_box(body.st(skin), T(Vector3(0.36, 0.72, 0.12)), Vector3(0.15, 0.6, 0.17))
			add_box(body.st(skin), T(Vector3(0, 1.12, 0.24)), Vector3(0.34, 0.3, 0.32))
			add_cylinder(body.st(horn), T(Vector3(-0.16, 1.24, 0.2), Vector3(0, 0, 0.7)), 0.06, 0.0, 0.34, 4)
			add_cylinder(body.st(horn), T(Vector3(0.16, 1.24, 0.2), Vector3(0, 0, -0.7)), 0.06, 0.0, 0.34, 4)
			add_box(body.st(eyes), T(Vector3(-0.085, 1.15, 0.41)), Vector3(0.1, 0.07, 0.03))
			add_box(body.st(eyes), T(Vector3(0.085, 1.15, 0.41)), Vector3(0.1, 0.07, 0.03))
			# Bog glow tattered mantle so raiders silhouette against the cobbles
			add_box(body.st(mat("hide", Color(0.35, 0.45, 0.3), Vector2.ONE, DuskPalette.NEON_GREEN, 0.25, DuskPalette.NEON_GREEN, 0.6)), T(Vector3(0, 0.98, -0.12), Vector3(0.35, 0, 0)), Vector3(0.62, 0.16, 0.36))
			add_box(weapon.st(mat("bark")), T(Vector3(0, 0.25, 0)), Vector3(0.05, 0.55, 0.05))
			add_box(weapon.st(glow(DuskPalette.NEON_GREEN, 1.6, 0.4)), T(Vector3(0, 0.58, 0.12)), Vector3(0.04, 0.3, 0.3))
	var body_mi := instance(body.commit(), "Body")
	root.add_child(body_mi)
	var pivot := Node3D.new()
	pivot.name = "WeaponPivot"
	pivot.position = Vector3(0.34, 0.72, 0.14)
	pivot.add_child(instance(weapon.commit(), "Weapon"))
	root.add_child(pivot)
	if kind == "villager":
		var g := Builder.new()
		add_box(g.st(mat("hide", Color(0.9, 0.8, 0.6))), T(Vector3(0, 0, 0)), Vector3(0.3, 0.3, 0.26))
		add_crystal(g.st(glow(DuskPalette.GOLD, 2.0)), T(Vector3(0, 0.12, 0)), 0.1, 0.22, 4)
		var gold_mi := instance(g.commit(), "CarryGold")
		gold_mi.position = Vector3(0, 1.0, -0.25)
		gold_mi.visible = false
		root.add_child(gold_mi)
		var t := Builder.new()
		add_cylinder(t.st(mat("bark")), T(Vector3(-0.35, 0, 0), Vector3(0, 0, -PI * 0.5)), 0.1, 0.1, 0.7, 5)
		add_cylinder(t.st(mat("bark")), T(Vector3(-0.35, 0.16, 0.06), Vector3(0, 0, -PI * 0.5)), 0.09, 0.09, 0.7, 5)
		var timber_mi := instance(t.commit(), "CarryTimber")
		timber_mi.position = Vector3(0, 1.05, -0.2)
		timber_mi.visible = false
		root.add_child(timber_mi)
	if kind == "mire_brute":
		root.scale = Vector3.ONE * 1.4
	return root

## Always on soft team disc under every unit, blue for the Lantern Wardens and marsh green for the Mirekin
static func team_marker(radius: float, team: int) -> MeshInstance3D:
	var key := "team_marker_%s_%d" % [radius, team]
	if not _mesh_cache.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		add_ring(st, radius * 0.62, radius, 18)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var c := DuskPalette.team_color(team) if team >= 0 else Color(0.9, 0.8, 0.6)
		m.albedo_color = Color(c.r, c.g, c.b, 0.55)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		var mesh := st.commit()
		mesh.surface_set_material(0, m)
		_mesh_cache[key] = mesh
	var mi := instance(_mesh_cache[key], "TeamMarker")
	mi.position.y = 0.06
	return mi

static func selection_ring(radius: float, team: int) -> MeshInstance3D:
	var key := "ring_%s_%d" % [radius, team]
	if not _mesh_cache.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		add_ring(st, radius * 0.82, radius, 20)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.45, 0.95, 1.0, 0.9) if team == 0 else Color(1.0, 0.35, 0.3, 0.9)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mesh := st.commit()
		mesh.surface_set_material(0, m)
		_mesh_cache[key] = mesh
	var mi := instance(_mesh_cache[key], "SelectionRing")
	mi.position.y = 0.08
	return mi

static func ghost_material(ok: bool) -> StandardMaterial3D:
	var key := "ghost_%s" % ok
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.3, 1.0, 0.55, 0.45) if ok else Color(1.0, 0.25, 0.25, 0.45)
	_mat_cache[key] = m
	return m
