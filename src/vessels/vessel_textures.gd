## Procedural PBR texture generator & cache for Keersy River Race v0.3.3 vessels.
## Generates albedo, normal, and roughness ImageTextures once per session and caches them
## so spawning many vessels stays fast and 100% WebGL2 / OpenGL3 compatible.
class_name VesselTextures
extends RefCounted

static var _cache: Dictionary = {}

static func _hash2(x: float, y: float) -> float:
	var n: float = sin(x * 127.1 + y * 311.7) * 43758.5453123
	return n - floor(n)

static func _vnoise(x: float, y: float) -> float:
	var ix: float = floor(x)
	var iy: float = floor(y)
	var fx: float = x - ix
	var fy: float = y - iy
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uy: float = fy * fy * (3.0 - 2.0 * fy)
	var a: float = _hash2(ix, iy)
	var b: float = _hash2(ix + 1.0, iy)
	var c: float = _hash2(ix, iy + 1.0)
	var d: float = _hash2(ix + 1.0, iy + 1.0)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)

static func _fbm(x: float, y: float, octaves: int = 4) -> float:
	var val: float = 0.0
	var amp: float = 0.5
	var freq: float = 1.0
	for _i: int in range(octaves):
		val += amp * _vnoise(x * freq, y * freq)
		freq *= 2.03
		amp *= 0.5
	return val

static func _normal_from_height(heights: PackedFloat32Array, w: int, h: int, strength: float) -> ImageTexture:
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	for y: int in range(h):
		var ym: int = (y - 1 + h) % h
		var yp: int = (y + 1) % h
		for x: int in range(w):
			var xm: int = (x - 1 + w) % w
			var xp: int = (x + 1) % w
			var dx: float = (heights[y * w + xp] - heights[y * w + xm]) * strength
			var dy: float = (heights[yp * w + x] - heights[ym * w + x]) * strength
			var n: Vector3 = Vector3(-dx, -dy, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	return ImageTexture.create_from_image(img)

## Returns { "albedo": ImageTexture, "normal": ImageTexture, "roughness": ImageTexture }
## UV convention on outer cedar log: u = radial angle (0..1, keel at 0.5), v = length (0..1).
static func get_cedar_bark_maps() -> Dictionary:
	if _cache.has("cedar_bark"):
		return _cache["cedar_bark"]
	var w: int = 256
	var h: int = 256
	var alb: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var rgh: Image = Image.create(w, h, false, Image.FORMAT_L8)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(w * h)

	for y: int in range(h):
		var v: float = float(y) / float(h)
		for x: int in range(w):
			var u: float = float(x) / float(w)
			# Sinuous longitudinal bark ridges running along v (log length)
			var warp: float = _fbm(u * 10.0, v * 5.0, 3) * 0.35
			var ridge_base: float = sin((u * 26.0 + warp * 4.5) * TAU) * 0.5 + 0.5
			var fine: float = _fbm(u * 42.0, v * 14.0, 4)
			var crack: float = clampf((ridge_base * 0.65 + fine * 0.35), 0.0, 1.0)
			# Deep bark fissures where crack is low
			var fissure: float = smoothstep(0.18, 0.55, crack)
			heights[y * w + x] = fissure * 0.8 + fine * 0.2

			# Warm redwood/cedar palette
			var dark_bark: Color = Color(0.16, 0.08, 0.04)
			var mid_bark: Color = Color(0.41, 0.22, 0.11)
			var light_bark: Color = Color(0.58, 0.35, 0.18)
			var col: Color = dark_bark.lerp(mid_bark, fissure)
			col = col.lerp(light_bark, smoothstep(0.62, 0.92, crack) * 0.65)

			# Subtle mossy/weathered flecks
			var moss_n: float = _fbm(u * 18.0 + 7.3, v * 18.0 + 2.1, 3)
			if moss_n > 0.72 and fissure < 0.5:
				col = col.lerp(Color(0.22, 0.29, 0.14), (moss_n - 0.72) * 1.4)

			# Wet waterline darkening along lower hull (u near 0.5 is bottom keel)
			var keel_dist: float = absf(u - 0.5) * 2.0  # 0 at keel, 1 at top
			var wet: float = 1.0 - smoothstep(0.22, 0.55, keel_dist)
			col = col.lerp(col * Color(0.58, 0.55, 0.52), wet * 0.75)

			var rough_val: float = lerpf(0.88 - fissure * 0.10, 0.34, wet)
			alb.set_pixel(x, y, col)
			rgh.set_pixel(x, y, Color(rough_val, rough_val, rough_val))

	var res: Dictionary = {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _normal_from_height(heights, w, h, 3.2),
		"roughness": ImageTexture.create_from_image(rgh),
	}
	_cache["cedar_bark"] = res
	return res

## Warm planed/carved inner cedar timber for hollowed trough, bench, and canoe paddle.
static func get_carved_wood_maps() -> Dictionary:
	if _cache.has("carved_wood"):
		return _cache["carved_wood"]
	var w: int = 256
	var h: int = 256
	var alb: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(w * h)

	for y: int in range(h):
		var v: float = float(y) / float(h)
		for x: int in range(w):
			var u: float = float(x) / float(w)
			var wobble: float = _fbm(u * 6.0, v * 3.0, 3) * 0.4
			var rings: float = sin((u * 14.0 + wobble * 5.0) * TAU) * 0.5 + 0.5
			var grain: float = _fbm(u * 38.0, v * 8.0, 3)
			var g: float = rings * 0.65 + grain * 0.35
			heights[y * w + x] = g
			var c_dark: Color = Color(0.46, 0.28, 0.14)
			var c_warm: Color = Color(0.76, 0.54, 0.30)
			var c_hi: Color = Color(0.86, 0.66, 0.40)
			var col: Color = c_dark.lerp(c_warm, smoothstep(0.15, 0.72, g))
			col = col.lerp(c_hi, smoothstep(0.72, 0.96, g) * 0.55)
			alb.set_pixel(x, y, col)

	var res: Dictionary = {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _normal_from_height(heights, w, h, 1.4),
	}
	_cache["carved_wood"] = res
	return res

## Composite whitewater slalom kayak racing livery (albedo + roughness + subtle carbon-weave normal).
## UV convention on kayak hull: u = radial angle (0 = top center, 0.25 = right chine, 0.5 = bottom keel, 0.75 = left chine), v = length (0 = bow, 1 = stern).
static func get_kayak_livery_maps() -> Dictionary:
	if _cache.has("kayak_livery"):
		return _cache["kayak_livery"]
	var w: int = 256
	var h: int = 256
	var alb: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var rgh: Image = Image.create(w, h, false, Image.FORMAT_L8)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(w * h)

	var c_cyan: Color = Color(0.04, 0.58, 0.72)
	var c_deep_cyan: Color = Color(0.02, 0.38, 0.52)
	var c_white: Color = Color(0.96, 0.97, 0.99)
	var c_crimson: Color = Color(0.96, 0.26, 0.08)
	var c_carbon: Color = Color(0.11, 0.12, 0.15)
	var c_carbon_hi: Color = Color(0.20, 0.22, 0.26)

	for y: int in range(h):
		var v: float = float(y) / float(h)  # 0 = bow, 1 = stern
		for x: int in range(w):
			var u: float = float(x) / float(w)
			# Distance from top center line (0 at top deck center, 1 at bottom keel)
			var top_d: float = minf(u, 1.0 - u) * 2.0  # 0..1

			# Carbon-fibre reinforced bow & stern nose caps (v < 0.13 or v > 0.88)
			var weave: float = 1.0 if ((x / 3 + y / 3) % 2 == 0) else 0.0
			var col: Color = c_cyan
			var rough_val: float = 0.15
			var h_val: float = 0.5

			if v < 0.12 or v > 0.88:
				col = c_carbon.lerp(c_carbon_hi, weave * 0.65)
				rough_val = 0.24 + weave * 0.08
				h_val = 0.45 + weave * 0.12
			else:
				# Lower hull = sleek cyan/deep-cyan; upper deck = crisp racing white
				var chine_pos: float = 0.44 + sin(v * PI) * 0.06
				if top_d < chine_pos - 0.08:
					col = c_white
					# Subtle central racing pinstripe down the foredeck/aftdeck
					if top_d < 0.055:
						col = c_crimson
					elif top_d < 0.085:
						col = c_carbon
				elif top_d < chine_pos + 0.04:
					# Bold crimson-orange racing stripe along the flared chine!
					col = c_crimson
				elif top_d < chine_pos + 0.075:
					col = c_carbon
				else:
					col = c_cyan.lerp(c_deep_cyan, smoothstep(0.65, 1.0, top_d))

				# Dynamic forward chevron accent near bow
				var chev: float = absf((v - 0.20) - top_d * 0.18)
				if chev < 0.022 and top_d < 0.55:
					col = c_crimson

			alb.set_pixel(x, y, col)
			rgh.set_pixel(x, y, Color(rough_val, rough_val, rough_val))
			heights[y * w + x] = h_val

	var res: Dictionary = {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _normal_from_height(heights, w, h, 0.9),
		"roughness": ImageTexture.create_from_image(rgh),
	}
	_cache["kayak_livery"] = res
	return res

## Fine carbon-weave / neoprene micro-texture for kayak paddle shaft & spray skirt.
static func get_carbon_weave_maps() -> Dictionary:
	if _cache.has("carbon_weave"):
		return _cache["carbon_weave"]
	var w: int = 128
	var h: int = 128
	var alb: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(w * h)
	for y: int in range(h):
		for x: int in range(w):
			var wv: float = 1.0 if (((x / 3) + (y / 3)) % 2 == 0) else 0.0
			var c: float = lerpf(0.11, 0.21, wv)
			alb.set_pixel(x, y, Color(c, c * 1.02, c * 1.08))
			heights[y * w + x] = 0.4 + wv * 0.2
	var res: Dictionary = {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _normal_from_height(heights, w, h, 1.1),
	}
	_cache["carbon_weave"] = res
	return res
