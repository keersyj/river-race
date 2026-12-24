## Tiny 128x128 cached procedural detail textures (v0.4.2).
## Generated once at startup (<10 ms total) and reused across batched riverbanks,
## buildings, bridges, canyon rock, and wooden vessels for rich surface craft at near-zero cost.
class_name SceneryTextures
extends RefCounted

const TEX_SIZE: int = 128
static var _cache: Dictionary = {}

static func _hash(ix: int, iy: int, seed_v: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263 + seed_v * 1442695041) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0

static func _tile_noise(u: float, v: float, period: int, seed_v: int) -> float:
	var x: float = u * float(period)
	var y: float = v * float(period)
	var ix: int = int(floor(x))
	var iy: int = int(floor(y))
	var fx: float = x - float(ix)
	var fy: float = y - float(iy)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var x0: int = posmod(ix, period)
	var x1: int = posmod(ix + 1, period)
	var y0: int = posmod(iy, period)
	var y1: int = posmod(iy + 1, period)
	var a: float = _hash(x0, y0, seed_v)
	var b: float = _hash(x1, y0, seed_v)
	var c: float = _hash(x0, y1, seed_v)
	var d: float = _hash(x1, y1, seed_v)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)

## Subtle organic grass / riverbank variation (neutral-light multiplicative detail map).
static func get_grass_detail() -> ImageTexture:
	if _cache.has("grass"):
		return _cache["grass"] as ImageTexture
	var img: Image = Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	var inv: float = 1.0 / float(TEX_SIZE)
	for y: int in range(TEX_SIZE):
		var v: float = float(y) * inv
		for x: int in range(TEX_SIZE):
			var u: float = float(x) * inv
			var n1: float = _tile_noise(u, v, 8, 11)
			var n2: float = _tile_noise(u, v, 24, 29)
			var blade: float = _tile_noise(u, v, 48, 53)
			var lum: float = clampf(0.84 + n1 * 0.14 + n2 * 0.08 + (blade - 0.5) * 0.08, 0.76, 1.0)
			# Slight warm-sunlit vs cool-moss tint shift
			var r: float = clampf(lum * (0.97 + 0.05 * n1), 0.0, 1.0)
			var g: float = clampf(lum * (1.01 + 0.03 * n2), 0.0, 1.0)
			var b: float = clampf(lum * 0.94, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b))
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache["grass"] = tex
	return tex

## Subtle Victorian brick / stone masonry grain for bridges, buildings, and canyon rock.
static func get_masonry_detail() -> ImageTexture:
	if _cache.has("masonry"):
		return _cache["masonry"] as ImageTexture
	var img: Image = Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	var inv: float = 1.0 / float(TEX_SIZE)
	var rows: int = 16
	var cols: int = 8
	for y: int in range(TEX_SIZE):
		var v: float = float(y) * inv
		var row_f: float = v * float(rows)
		var row_i: int = int(floor(row_f))
		var row_frac: float = row_f - float(row_i)
		var stagger: float = 0.5 if (row_i & 1) == 1 else 0.0
		for x: int in range(TEX_SIZE):
			var u: float = float(x) * inv
			var col_f: float = u * float(cols) + stagger
			var col_i: int = int(floor(col_f))
			var col_frac: float = col_f - float(col_i)
			var mortar: float = 1.0
			if row_frac < 0.11 or col_frac < 0.07:
				mortar = 0.86
			var brick_var: float = 0.92 + 0.10 * _hash(posmod(col_i, cols), posmod(row_i, rows), 71)
			var grain: float = (_tile_noise(u, v, 32, 97) - 0.5) * 0.08
			var lum: float = clampf(brick_var * mortar + grain, 0.74, 1.0)
			img.set_pixel(x, y, Color(lum, lum * 0.99, lum * 0.97))
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache["masonry"] = tex
	return tex

## Subtle warm wood grain for wooden boats, sculls, docks, and narrowboat trim.
static func get_wood_detail() -> ImageTexture:
	if _cache.has("wood"):
		return _cache["wood"] as ImageTexture
	var img: Image = Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	var inv: float = 1.0 / float(TEX_SIZE)
	for y: int in range(TEX_SIZE):
		var v: float = float(y) * inv
		for x: int in range(TEX_SIZE):
			var u: float = float(x) * inv
			var streak: float = _tile_noise(u, v, 4, 131) * 0.5 + _tile_noise(u * 0.25, v, 16, 157) * 0.5
			var ring: float = 0.5 + 0.5 * sin((u * 10.0 + streak * 2.4) * TAU)
			var fine: float = (_tile_noise(u, v, 32, 181) - 0.5) * 0.06
			var lum: float = clampf(0.86 + ring * 0.10 + fine, 0.78, 1.0)
			img.set_pixel(x, y, Color(lum, lum * 0.98, lum * 0.95))
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache["wood"] = tex
	return tex
