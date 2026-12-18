class_name PixelTextureFactory
extends RefCounted
## Generates crisp 32 x 32 pixel art textures in the Shadow of the Fen palette at runtime.
## Textures are cached by key and always sampled with nearest filtering by the dusk shader
## so surfaces read as retro low poly 3D rather than smooth plastic.
## Add a new surface by adding a key to image() and a small painter function below.

const SIZE := 32
static var _tex_cache: Dictionary = {}
static var _img_cache: Dictionary = {}

static func texture(key: String) -> Texture2D:
	if _tex_cache.has(key):
		return _tex_cache[key]
	var tex := ImageTexture.create_from_image(image(key))
	_tex_cache[key] = tex
	return tex

static func image(key: String) -> Image:
	if _img_cache.has(key):
		return _img_cache[key]
	var img: Image
	match key:
		"grass":
			img = _grass(DuskPalette.GRASS_DARK, DuskPalette.GRASS, DuskPalette.GRASS_LIGHT, 11, true)
		"forest_floor":
			img = _grass(Color("142219"), Color("1a2d21"), Color("27402c"), 12, false)
		"cobble":
			img = _cobble(Color("4a4a5e"), Color("666580"), Color("15131d"), 21)
		"dirt":
			img = _speckle(Color("3a2c24"), Color("4b3a2d"), Color("241a15"), 31)
		"mire":
			img = _mire(41)
		"riverbed":
			img = _speckle(Color("16283a"), Color("20384c"), Color("0d1722"), 51)
		"planks":
			img = _planks(DuskPalette.TIMBER, DuskPalette.TIMBER_LIGHT, DuskPalette.TIMBER_DARK, 61)
		"shingles":
			img = _shingles(DuskPalette.ROOF_SLATE, DuskPalette.ROOF_SLATE_LIGHT, Color("150f26"), 71)
		"thatch":
			img = _thatch(81)
		"stone_bricks":
			img = _bricks(DuskPalette.STONE, DuskPalette.STONE_LIGHT, Color("1e1d2a"), 91)
		"bark":
			img = _bark(101)
		"needles":
			img = _needles(111)
		"rock":
			img = _speckle(Color("383648"), Color("4c4960"), Color("211f30"), 121)
		"cloth":
			img = _speckle(Color("d8d4e8"), Color("f0ecff"), Color("a8a4c0"), 131)
		"metal":
			img = _metal(141)
		"mire_skin":
			img = _speckle(DuskPalette.MIRE_SKIN, Color("4d6c3c"), DuskPalette.MIRE_DARK, 151)
		"crystal":
			img = _crystal(161)
		"skin":
			img = _speckle(DuskPalette.SKIN, Color("d8ad8c"), Color("a87a5e"), 171)
		"hide":
			img = _speckle(Color("4a3424"), Color("5c4430"), Color("2c1e14"), 181)
		_:
			img = _flat(Color.WHITE)
	_img_cache[key] = img
	return img

static func _new_img() -> Image:
	return Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)

static func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r

static func _flat(c: Color) -> Image:
	var img := _new_img()
	img.fill(c)
	return img

static func _jitter(c: Color, r: RandomNumberGenerator, amt: float) -> Color:
	var k := r.randf_range(-amt, amt)
	return Color(clampf(c.r + k, 0, 1), clampf(c.g + k, 0, 1), clampf(c.b + k * 1.2, 0, 1), 1)

static func _grass(dark: Color, mid: Color, light: Color, s: int, flowers: bool) -> Image:
	var img := _new_img()
	var r := _rng(s)
	for y in SIZE:
		for x in SIZE:
			var v := r.randf()
			var c := mid
			if v < 0.3:
				c = dark
			elif v > 0.86:
				c = light
			img.set_pixel(x, y, _jitter(c, r, 0.02))
	for i in 26:
		var bx := r.randi_range(0, SIZE - 1)
		var by := r.randi_range(1, SIZE - 1)
		img.set_pixel(bx, by, light.lightened(0.12))
		img.set_pixel(bx, by - 1, light)
	if flowers:
		for i in 3:
			var fx := r.randi_range(0, SIZE - 1)
			var fy := r.randi_range(0, SIZE - 1)
			img.set_pixel(fx, fy, Color("9b7ad8") if i % 2 == 0 else Color("7fd8c8"))
	return img

static func _speckle(a: Color, b: Color, d: Color, s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	for y in SIZE:
		for x in SIZE:
			var v := r.randf()
			var c := a
			if v > 0.7:
				c = b
			elif v < 0.15:
				c = d
			img.set_pixel(x, y, _jitter(c, r, 0.025))
	return img

static func _cobble(a: Color, b: Color, mortar: Color, s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	var stone_cols := {}
	for y in SIZE:
		var row := y / 8
		var ly := y % 8
		var off := 4 if row % 2 == 1 else 0
		for x in SIZE:
			var xx := (x + off) % SIZE
			var col := xx / 8
			var lx := xx % 8
			var key := Vector2i(col, row)
			if not stone_cols.has(key):
				stone_cols[key] = a.lerp(b, r.randf()).darkened(r.randf_range(0.0, 0.15))
			var c: Color = stone_cols[key]
			if lx == 0 or ly == 0:
				c = mortar
			elif lx == 1 or ly == 1:
				c = c.lightened(0.18)
			elif lx == 7 or ly == 7:
				c = c.darkened(0.36)
			img.set_pixel(x, y, _jitter(c, r, 0.03))
	return img

static func _bricks(a: Color, b: Color, mortar: Color, s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	var cols := {}
	for y in SIZE:
		var row := y / 6
		var ly := y % 6
		var off := 6 if row % 2 == 1 else 0
		for x in SIZE:
			var xx := (x + off) % SIZE
			var col := xx / 12
			var lx := xx % 12
			var key := Vector2i(col, row)
			if not cols.has(key):
				cols[key] = a.lerp(b, r.randf()).darkened(r.randf_range(0.0, 0.2))
			var c: Color = cols[key]
			if lx == 0 or ly == 0:
				c = mortar
			elif ly == 1:
				c = c.lightened(0.1)
			img.set_pixel(x, y, _jitter(c, r, 0.025))
	return img

static func _planks(a: Color, b: Color, gap: Color, s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	for y in SIZE:
		var plank := y / 8
		var base := a if plank % 2 == 0 else b
		for x in SIZE:
			var c := base
			if y % 8 == 0:
				c = gap
			elif (x + plank * 11) % 16 == 0:
				c = gap
			elif r.randf() < 0.18:
				c = base.darkened(0.18)
			img.set_pixel(x, y, _jitter(c, r, 0.02))
	return img

static func _shingles(a: Color, b: Color, gap: Color, s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	for y in SIZE:
		var row := y / 5
		var off := 3 if row % 2 == 1 else 0
		for x in SIZE:
			var lx := (x + off) % 6
			var ly := y % 5
			var c := a.lerp(b, float(ly) / 5.0)
			if lx == 0 or ly == 4:
				c = gap
			img.set_pixel(x, y, _jitter(c, r, 0.03))
	return img

static func _thatch(s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	for x in SIZE:
		var base := DuskPalette.THATCH.darkened(r.randf_range(0.0, 0.35))
		for y in SIZE:
			var c := base
			if y % 8 == 7:
				c = base.darkened(0.45)
			img.set_pixel(x, y, _jitter(c, r, 0.03))
	return img

static func _bark(s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	for x in SIZE:
		var base := Color("3a281e").darkened(r.randf_range(0.0, 0.3))
		for y in SIZE:
			var c := base
			if (x + y / 6) % 5 == 0:
				c = Color("1c120c")
			img.set_pixel(x, y, _jitter(c, r, 0.03))
	return img

static func _needles(s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	for y in SIZE:
		for x in SIZE:
			var v := r.randf()
			var c := DuskPalette.PINE
			if v < 0.35:
				c = DuskPalette.PINE_DARK
			elif v > 0.85:
				c = DuskPalette.PINE_LIGHT
			if (x + y) % 7 == 0 and r.randf() < 0.5:
				c = DuskPalette.PINE_DARK.darkened(0.3)
			img.set_pixel(x, y, _jitter(c, r, 0.02))
	return img

static func _mire(s: int) -> Image:
	var img := _speckle(Color("1e2a1c"), Color("2a3824"), Color("111a10"), s)
	var r := _rng(s + 7)
	for i in 10:
		img.set_pixel(r.randi_range(0, SIZE - 1), r.randi_range(0, SIZE - 1), DuskPalette.NEON_GREEN.darkened(0.3))
	return img

static func _metal(s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	for y in SIZE:
		for x in SIZE:
			var c := DuskPalette.IRON.lerp(DuskPalette.IRON_LIGHT, float(y % 8) / 10.0)
			if y % 8 == 0:
				c = Color("1a1b24")
			if (x % 8 == 3) and (y % 8 == 4):
				c = DuskPalette.IRON_LIGHT.lightened(0.25)
			img.set_pixel(x, y, _jitter(c, r, 0.02))
	return img

static func _crystal(s: int) -> Image:
	var img := _new_img()
	var r := _rng(s)
	for y in SIZE:
		for x in SIZE:
			var t := float((x + y) % 16) / 16.0
			var c := Color("1aa86a").lerp(Color("aaffd8"), t * t)
			img.set_pixel(x, y, _jitter(c, r, 0.03))
	return img

## Builds the per map terrain albedo atlas. tile_keys is one texture key per tile.
static func compose_terrain(w: int, h: int, tile_keys: PackedStringArray, px_per_tile: int, seed_value: int) -> Image:
	var out := Image.create_empty(w * px_per_tile, h * px_per_tile, false, Image.FORMAT_RGBA8)
	for ty in h:
		for tx in w:
			var src := image(tile_keys[ty * w + tx])
			var sx := (tx * px_per_tile) % SIZE
			var sy := (ty * px_per_tile) % SIZE
			out.blit_rect(src, Rect2i(sx, sy, px_per_tile, px_per_tile), Vector2i(tx * px_per_tile, ty * px_per_tile))
	# Dither the borders between different surfaces so roads and mire edges feel hand painted
	var r := _rng(seed_value)
	for ty in h:
		for tx in w:
			var k := tile_keys[ty * w + tx]
			for n in [Vector2i(1, 0), Vector2i(0, 1)]:
				var nx: int = tx + n.x
				var ny: int = ty + n.y
				if nx >= w or ny >= h:
					continue
				var nk := tile_keys[ny * w + nx]
				if nk == k:
					continue
				var src_a := image(k)
				var src_b := image(nk)
				for i in px_per_tile:
					for d in 3:
						if r.randf() > 0.5 - d * 0.12:
							continue
						if n.x == 1:
							var bx := (tx + 1) * px_per_tile - 1 - d
							var bx2 := (tx + 1) * px_per_tile + d
							var by := ty * px_per_tile + i
							out.set_pixel(bx, by, src_b.get_pixel(bx % SIZE, by % SIZE))
							out.set_pixel(bx2, by, src_a.get_pixel(bx2 % SIZE, by % SIZE))
						else:
							var cy := (ty + 1) * px_per_tile - 1 - d
							var cy2 := (ty + 1) * px_per_tile + d
							var cx := tx * px_per_tile + i
							out.set_pixel(cx, cy, src_b.get_pixel(cx % SIZE, cy % SIZE))
							out.set_pixel(cx, cy2, src_a.get_pixel(cx % SIZE, cy2 % SIZE))
	return out
