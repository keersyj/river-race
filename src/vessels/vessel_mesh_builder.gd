## Procedural high-detail ArrayMesh builder & cache for Keersy River Race v0.3.3 vessels.
## Every mesh is built with verified clockwise outward-facing winding, smooth area-weighted
## vertex normals, and clean UVs for OpenGL3 / WebGL2 PBR rendering.
class_name VesselMeshBuilder
extends RefCounted

static var _cache: Dictionary = {}

# ------------------------------------------------------------------------------
# Generic verified lofted-grid ArrayMesh builder
# ------------------------------------------------------------------------------
## Builds a smooth-shaded ArrayMesh from a 2D grid of rings:
##   rings[iz][ia] = Vector3 position, uvs[iz][ia] = Vector2 UV.
##   centers[iz] = approximate interior centerline point for ring iz (used to verify outward winding).
##   closed_u = true wraps last radial vertex to first.
static func _build_loft(
	rings: Array,
	uvs: Array,
	centers: Array,
	closed_u: bool = true,
	cap_start: bool = true,
	cap_end: bool = true,
	invert_outward: bool = false
) -> ArrayMesh:
	var nz: int = rings.size()
	var na: int = (rings[0] as Array).size()
	var verts: PackedVector3Array = PackedVector3Array()
	var uv_arr: PackedVector2Array = PackedVector2Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()

	var cols: int = na + (1 if closed_u else 0)
	verts.resize(nz * cols)
	uv_arr.resize(nz * cols)
	norms.resize(nz * cols)

	for iz: int in range(nz):
		var ring: Array = rings[iz]
		var uv_ring: Array = uvs[iz]
		for ia: int in range(cols):
			var src_i: int = ia % na
			var idx: int = iz * cols + ia
			verts[idx] = ring[src_i]
			var uv_v: Vector2 = uv_ring[src_i]
			if closed_u and ia == na:
				uv_v = Vector2(1.0, uv_v.y)
			uv_arr[idx] = uv_v
			norms[idx] = Vector3.ZERO

	# Helper to push one verified-outward CW triangle and accumulate smooth normals
	for iz: int in range(nz - 1):
		var c_mid: Vector3 = ((centers[iz] as Vector3) + (centers[iz + 1] as Vector3)) * 0.5
		for ia: int in range(cols - 1):
			var i00: int = iz * cols + ia
			var i10: int = (iz + 1) * cols + ia
			var i11: int = (iz + 1) * cols + (ia + 1)
			var i01: int = iz * cols + (ia + 1)
			_push_verified_tri(verts, norms, indices, i00, i10, i11, c_mid, invert_outward)
			_push_verified_tri(verts, norms, indices, i00, i11, i01, c_mid, invert_outward)

	# Optional end caps
	if cap_start:
		var c0: Vector3 = centers[0]
		var tip0: Vector3 = _ring_avg(rings[0])
		var tip_idx: int = verts.size()
		verts.append(tip0)
		uv_arr.append(Vector2(0.5, 0.0))
		norms.append(Vector3.ZERO)
		var out_hint: Vector3 = (tip0 - (centers[1] as Vector3)).normalized()
		if invert_outward:
			out_hint = -out_hint
		for ia: int in range(cols - 1):
			var a: int = ia
			var b: int = ia + 1
			_push_directed_tri(verts, norms, indices, tip_idx, a, b, out_hint)

	if cap_end:
		var tip1: Vector3 = _ring_avg(rings[nz - 1])
		var tip_idx2: int = verts.size()
		verts.append(tip1)
		uv_arr.append(Vector2(0.5, 1.0))
		norms.append(Vector3.ZERO)
		var out_hint2: Vector3 = (tip1 - (centers[nz - 2] as Vector3)).normalized()
		if invert_outward:
			out_hint2 = -out_hint2
		var base_row: int = (nz - 1) * cols
		for ia: int in range(cols - 1):
			var a2: int = base_row + ia
			var b2: int = base_row + ia + 1
			_push_directed_tri(verts, norms, indices, tip_idx2, a2, b2, out_hint2)

	# Weld seam normals when closed_u so there is no shading seam along u=0/1
	if closed_u:
		for iz: int in range(nz):
			var i_first: int = iz * cols
			var i_last: int = iz * cols + na
			var n_sum: Vector3 = norms[i_first] + norms[i_last]
			norms[i_first] = n_sum
			norms[i_last] = n_sum

	for i: int in range(norms.size()):
		if norms[i].length_squared() > 1e-8:
			norms[i] = norms[i].normalized()
		else:
			norms[i] = Vector3.UP

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uv_arr
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _ring_avg(ring: Array) -> Vector3:
	var s: Vector3 = Vector3.ZERO
	for p: Variant in ring:
		s += p as Vector3
	return s / maxf(float(ring.size()), 1.0)

static func _push_verified_tri(
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	indices: PackedInt32Array,
	i0: int, i1: int, i2: int,
	center: Vector3,
	invert_outward: bool
) -> void:
	var p0: Vector3 = verts[i0]
	var p1: Vector3 = verts[i1]
	var p2: Vector3 = verts[i2]
	var tri_c: Vector3 = (p0 + p1 + p2) / 3.0
	var out_hint: Vector3 = tri_c - center
	if invert_outward:
		out_hint = -out_hint
	_push_directed_tri(verts, norms, indices, i0, i1, i2, out_hint)

static func _push_directed_tri(
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	indices: PackedInt32Array,
	i0: int, i1: int, i2: int,
	out_hint: Vector3
) -> void:
	var p0: Vector3 = verts[i0]
	var p1: Vector3 = verts[i1]
	var p2: Vector3 = verts[i2]
	# In Godot 4, CW front-face (i0, i1, i2) has outward normal (p2 - p0).cross(p1 - p0).
	var n: Vector3 = (p2 - p0).cross(p1 - p0)
	if n.length_squared() < 1e-10:
		return
	if n.dot(out_hint) < 0.0:
		var tmp: int = i1
		i1 = i2
		i2 = tmp
		n = -n
	indices.append(i0)
	indices.append(i1)
	indices.append(i2)
	norms[i0] += n
	norms[i1] += n
	norms[i2] += n

# ==============================================================================
# 1. LOG FLUME — Sculpted Carved Cedar Hollowed-Out Log
# ==============================================================================

static func _log_profile(t: float) -> Dictionary:
	# t in 0..1: 0 = bow (z = -2.28), 1 = stern (z = +2.15)
	var z: float = lerpf(-2.28, 2.15, t)
	# Organic cedar trunk taper: upturned tapered bow prow, full mid-beam, rounded stern
	var bow_taper: float = smoothstep(0.0, 0.24, t)
	var stern_taper: float = smoothstep(1.0, 0.80, t)
	var rx: float = 0.22 + 0.58 * bow_taper * stern_taper
	var ry: float = 0.20 + 0.45 * bow_taper * stern_taper
	# Graceful upturned dugout bow prow + slight stern lift
	var y_center: float = 0.26 + pow(maxf(0.0, (0.28 - t) / 0.28), 2.0) * 0.34 		+ pow(maxf(0.0, (t - 0.80) / 0.20), 2.0) * 0.10
	# Cockpit cutout factor (smoothly 1.0 in riding trough z in [-1.18, +1.28])
	var cut: float = smoothstep(0.20, 0.30, t) * smoothstep(0.84, 0.74, t)
	return { "z": z, "rx": rx, "ry": ry, "yc": y_center, "cut": cut }

static func get_log_flume_outer_mesh() -> ArrayMesh:
	if _cache.has("log_outer"):
		return _cache["log_outer"]
	var nz: int = 30
	var na: int = 28
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)
		var pr: Dictionary = _log_profile(t)
		var z: float = pr["z"]
		var rx: float = pr["rx"]
		var ry: float = pr["ry"]
		var yc: float = pr["yc"]
		var cut: float = pr["cut"]
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			# angle = 0 at top (+Y), PI/2 at +X, PI at bottom keel (-Y), 3PI/2 at -X
			var ang: float = u * TAU
			# Subtle organic cedar bark irregularity (fluting & knots)
			var bark_bump: float = 1.0 + 0.028 * sin(ang * 7.0 + t * 9.0) + 0.018 * cos(ang * 13.0 - t * 6.0)
			var px: float = sin(ang) * rx * bark_bump
			var py: float = yc + cos(ang) * ry * bark_bump
			# Hollowed-out top cockpit recess: depress top arc smoothly into the carved trough
			var top_k: float = maxf(0.0, cos(ang))
			if cut > 0.001 and top_k > 0.35:
				var dip: float = smoothstep(0.35, 0.72, top_k) * cut
				py = lerpf(py, yc - ry * 0.22, dip)
				px *= lerpf(1.0, 0.78, dip)
			ring.append(Vector3(px, py, z))
			uv_r.append(Vector2(u, t * 2.2))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(0.0, yc - 0.12, z))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, true, true, false)
	_cache["log_outer"] = m
	return m

## Warm carved cedar interior trough liner & rounded wooden gunwale rim.
static func get_log_flume_trough_mesh() -> ArrayMesh:
	if _cache.has("log_trough"):
		return _cache["log_trough"]
	var nz: int = 18
	var na: int = 16
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var s: float = float(iz) / float(nz - 1)  # 0..1 along trough
		var t: float = lerpf(0.22, 0.82, s)
		var pr: Dictionary = _log_profile(t)
		var z: float = pr["z"]
		var rx: float = pr["rx"] * 0.77
		var ry: float = pr["ry"]
		var yc: float = pr["yc"]
		var end_rise: float = 1.0 - smoothstep(0.0, 0.14, s) * smoothstep(1.0, 0.86, s)
		var ring: Array = []
		var uv_r: Array = []
		# Open U-shaped trough cross-section from left rim (-1) through floor (0) to right rim (+1)
		for ia: int in range(na):
			var u: float = float(ia) / float(na - 1)  # 0..1
			var ang: float = lerpf(-PI * 0.44, PI * 0.44, u)
			var px: float = sin(ang) * rx
			var py: float = yc + 0.50 - cos(ang) * (ry * 0.64)
			py = lerpf(py, yc + 0.48, end_rise * 0.75)
			ring.append(Vector3(px, py, z))
			uv_r.append(Vector2(u, s * 1.8))
		rings.append(ring)
		uvs.append(uv_r)
		# Center is ABOVE the trough floor so normals point UP/INWARD toward the viewer!
		centers.append(Vector3(0.0, yc + 1.4, z))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, false, false, false, true)
	_cache["log_trough"] = m
	return m

## Forged-iron reinforcement strap hugging the exact contour of the log at parameter t (0..1).
static func get_log_iron_band_mesh(t_pos: float) -> ArrayMesh:
	var key: String = "log_band_%.2f" % t_pos
	if _cache.has(key):
		return _cache[key]
	var na: int = 28
	var dt: float = 0.018
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(2):
		var t: float = clampf(t_pos + (dt if iz == 1 else -dt), 0.02, 0.98)
		var pr: Dictionary = _log_profile(t)
		var z: float = pr["z"]
		var rx: float = pr["rx"] + 0.032
		var ry: float = pr["ry"] + 0.032
		var yc: float = pr["yc"]
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			var bark_bump: float = 1.0 + 0.028 * sin(ang * 7.0 + t * 9.0) + 0.018 * cos(ang * 13.0 - t * 6.0)
			ring.append(Vector3(sin(ang) * rx * bark_bump, yc + cos(ang) * ry * bark_bump, z))
			uv_r.append(Vector2(u, float(iz)))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(0.0, yc, z))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, false, false, false)
	_cache[key] = m
	return m

## Sculpted teardrop laminated wooden canoe paddle blade (length along -Y, width along Z).
static func get_canoe_paddle_blade_mesh() -> ArrayMesh:
	if _cache.has("canoe_blade"):
		return _cache["canoe_blade"]
	var nz: int = 12
	var na: int = 12
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)  # 0 = neck top, 1 = rounded tip
		var py: float = lerpf(0.0, -0.62, t)
		# Teardrop width profile: narrow at shaft neck, widest at 70%, rounded tip
		var w_prof: float = sin(pow(t, 0.72) * PI) * 0.125 + (1.0 - t) * 0.022
		var thick: float = lerpf(0.026, 0.008, t)
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			# Raised central spine rib
			var spine: float = 1.0 + 0.35 * pow(absf(cos(ang)), 3.0)
			var px: float = cos(ang) * thick * spine
			var pz: float = sin(ang) * w_prof
			ring.append(Vector3(px, py, pz))
			uv_r.append(Vector2(u, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(0.0, py, 0.0))
	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, true, true, false)
	_cache["canoe_blade"] = m
	return m

# ==============================================================================
# 2. RUBBER DUCK — Sculpted Glossy Classic Inflatable Duck
# ==============================================================================

static func get_duck_body_mesh() -> ArrayMesh:
	if _cache.has("duck_body"):
		return _cache["duck_body"]
	var nz: int = 30
	var na: int = 32
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)  # 0 = puffed chest (-1.38), 1 = upturned tail (+1.82)
		var z: float = lerpf(-1.38, 1.82, t)
		# Plump classic duck body silhouette
		var chest_bulge: float = sin(pow(t, 0.78) * PI)
		var tail_taper: float = smoothstep(1.0, 0.68, t)
		var rx: float = 0.10 + 1.06 * chest_bulge * (0.28 + 0.72 * tail_taper)
		var ry: float = 0.10 + 0.58 * chest_bulge * (0.30 + 0.70 * tail_taper)
		# Cute upturned pointed tail at rear + slight buoyant chest lift at front
		var tail_lift: float = pow(maxf(0.0, (t - 0.64) / 0.36), 1.9) * 0.68
		var chest_lift: float = pow(maxf(0.0, (0.22 - t) / 0.22), 1.8) * 0.20
		var yc: float = 0.34 + tail_lift + chest_lift

		# Recessed molded rider cockpit depression in back (t in 0.36..0.72)
		var seat_k: float = smoothstep(0.32, 0.44, t) * smoothstep(0.76, 0.64, t)
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cy: float = cos(ang)
			# Subtle molded PVC inflatable side-seam ridge near equator
			var seam: float = 1.0 + 0.022 * exp(-pow((cy + 0.05) * 9.0, 2.0))
			var px: float = sx * rx * seam
			var py: float = yc + cy * ry * (1.0 if cy >= 0.0 else 0.88)
			# Molded recessed cockpit bowl with soft rolled collar
			if seat_k > 0.001 and cy > 0.45:
				var bowl: float = smoothstep(0.58, 0.90, cy) * seat_k
				var rim: float = exp(-pow((cy - 0.62) * 7.5, 2.0)) * seat_k * 0.08
				py = py - bowl * 0.28 + rim
			ring.append(Vector3(px, py, z))
			uv_r.append(Vector2(u, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(0.0, yc, z))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, true, true, false)
	_cache["duck_body"] = m
	return m

## Graceful S-curved duck neck rising seamlessly into a sculpted plump round head.
static func get_duck_neck_head_mesh() -> ArrayMesh:
	if _cache.has("duck_neck_head"):
		return _cache["duck_neck_head"]
	var nz: int = 26
	var na: int = 28
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)  # 0 = chest base, 0.34 = neck, 0.67 = round head center, 1.0 = crown
		var py: float = lerpf(0.42, 1.82, t)
		var pz: float = -0.94 - sin(t * PI) * 0.18 - t * 0.14
		# True spherical round duck head (radius 0.44 matching vertical span 0.94..1.82 = 0.88 diameter!)
		var r_base: float = 0.52 * pow(maxf(0.0, 1.0 - t * 2.8), 1.4)
		var r_neck: float = 0.30 * (1.0 - smoothstep(0.75, 1.0, t))
		var head_u: float = clampf((py - 1.38) / 0.44, -1.0, 1.0)
		var r_head: float = sqrt(maxf(0.0, 1.0 - head_u * head_u)) * 0.44
		var rx: float = maxf(r_neck, maxf(r_base, r_head))
		var rz: float = rx * 1.05
		if t > 0.96:
			rx = maxf(rx, 0.05)
			rz = maxf(rz, 0.05)
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			# Soft cheek fullness on the head
			var cheek: float = 1.0 + (0.06 * exp(-pow((t - 0.68) * 6.0, 2.0)) * absf(sin(ang)))
			ring.append(Vector3(sin(ang) * rx * cheek, py, pz + cos(ang) * rz))
			uv_r.append(Vector2(u, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(0.0, py, pz))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, true, true, false)
	_cache["duck_neck_head"] = m
	return m

## Sculpted contoured side wing with 3 soft scalloped feather-tip lobes (side = -1 left, +1 right).
static func get_duck_wing_mesh(side: float) -> ArrayMesh:
	var key: String = "duck_wing_%d" % int(signf(side))
	if _cache.has(key):
		return _cache[key]
	var nz: int = 16
	var na: int = 18
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)  # 0 = front shoulder, 1 = scalloped feather tail tip
		var z: float = lerpf(-0.55, 0.88, t)
		var profile: float = sin(pow(t, 0.72) * PI)
		# Soft feather-lobe scalloping along rear half of the wing
		var scallop: float = 1.0 + (0.10 * sin(t * TAU * 2.5) * smoothstep(0.45, 0.95, t))
		var h_wing: float = (0.06 + 0.34 * profile) * scallop
		var thick: float = 0.04 + 0.17 * profile
		# Curved gently outward along duck's flank & slightly upturned at trailing tip
		var x_curve: float = side * (1.02 + 0.10 * sin(t * PI) - 0.18 * pow(t, 1.8))
		var y_curve: float = 0.44 + 0.12 * pow(t, 1.6)
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			var px: float = x_curve + cos(ang) * thick
			var py: float = y_curve + sin(ang) * h_wing
			ring.append(Vector3(px, py, z))
			uv_r.append(Vector2(u, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(x_curve, y_curve, z))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, true, true, false)
	_cache[key] = m
	return m

## Sculpted wide, flattened & smiling orange duck bill with upper/lower lip crease.
static func get_duck_bill_mesh() -> ArrayMesh:
	if _cache.has("duck_bill"):
		return _cache["duck_bill"]
	var nz: int = 16
	var na: int = 20
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)  # 0 = face root, 1 = rounded spoon tip
		var z: float = lerpf(-1.42, -1.96, t)
		var spoon: float = sin(pow(t, 0.65) * PI)
		var rx: float = 0.12 + 0.36 * (0.35 * (1.0 - t) + 0.85 * spoon)
		var ry: float = 0.04 + 0.16 * (0.55 * (1.0 - t) + 0.55 * spoon)
		# Gentle cheerful smile arch along the bill
		var yc: float = 1.24 - 0.04 * sin(t * PI * 0.85) + 0.03 * pow(t, 2.0)
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cy: float = cos(ang)
			# Subtle horizontal smile crease indent along the sides (cy near 0)
			var crease: float = 1.0 - 0.14 * exp(-pow(cy * 6.0, 2.0)) * smoothstep(0.1, 0.8, t)
			var px: float = sx * rx * crease
			var py: float = yc + cy * ry * (1.12 if cy > 0.0 else 0.82)
			ring.append(Vector3(px, py, z))
			uv_r.append(Vector2(u, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(0.0, yc, z))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, true, true, false)
	_cache["duck_bill"] = m
	return m

# ==============================================================================
# 3. KAYAK — Sleek Whitewater / Slalom Composite Kayak
# ==============================================================================

static func _kayak_beam(t: float) -> float:
	return 0.02 + 0.50 * pow(sin(pow(t, 0.92) * PI), 0.78)

static func get_kayak_hull_mesh() -> ArrayMesh:
	if _cache.has("kayak_hull"):
		return _cache["kayak_hull"]
	var nz: int = 34
	var na: int = 30
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)
		var z: float = lerpf(-2.45, 2.25, t)
		var rx: float = _kayak_beam(t)
		var ry_top: float = 0.04 + 0.30 * pow(sin(t * PI), 0.72)
		var ry_bot: float = 0.03 + 0.22 * pow(sin(t * PI), 0.78)
		var rocker: float = pow(maxf(0.0, (0.28 - t) / 0.28), 2.1) * 0.22 \
			+ pow(maxf(0.0, (t - 0.76) / 0.24), 2.1) * 0.14
		var yc: float = 0.10 + rocker
		var cock_k: float = smoothstep(0.45, 0.51, t) * smoothstep(0.68, 0.62, t)
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cy: float = cos(ang)
			var px: float = sx * rx * (1.0 + 0.06 * exp(-pow(cy * 4.5, 2.0)))
			var py: float
			if cy >= 0.0:
				py = yc + pow(cy, 0.82) * ry_top
			else:
				py = yc - pow(-cy, 0.90) * ry_bot
			if cock_k > 0.001 and cy > 0.48:
				var dip: float = smoothstep(0.52, 0.84, cy) * cock_k
				py = lerpf(py, yc - 0.06, dip)
			ring.append(Vector3(px, py, z))
			uv_r.append(Vector2(u, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(0.0, yc, z))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, true, true, false)
	_cache["kayak_hull"] = m
	return m

static func get_kayak_coaming_mesh() -> ArrayMesh:
	if _cache.has("kayak_coaming"):
		return _cache["kayak_coaming"]
	var nz: int = 36
	var na: int = 12
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	var rx_e: float = 0.30
	var rz_e: float = 0.46
	var z_off: float = 0.20
	var y_base: float = 0.39
	for iz: int in range(nz + 1):
		var t: float = float(iz) / float(nz)
		var theta: float = t * TAU
		var ex: float = sin(theta) * rx_e
		var ez: float = z_off + cos(theta) * rz_e
		var ey: float = y_base + maxf(0.0, -cos(theta)) * 0.045
		var rad_dir: Vector3 = Vector3(sin(theta), 0.0, cos(theta)).normalized()
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var phi: float = u * TAU
			var p: Vector3 = Vector3(ex, ey, ez) + rad_dir * (cos(phi) * 0.042) + Vector3(0.0, sin(phi) * 0.036, 0.0)
			ring.append(p)
			uv_r.append(Vector2(u, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(ex, ey, ez))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, false, false, false)
	_cache["kayak_coaming"] = m
	return m

static func get_kayak_spray_skirt_mesh() -> ArrayMesh:
	if _cache.has("kayak_skirt"):
		return _cache["kayak_skirt"]
	var nz: int = 8
	var na: int = 28
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)
		var rx: float = lerpf(0.30, 0.24, pow(t, 0.65))
		var rz: float = lerpf(0.45, 0.21, pow(t, 0.65))
		var py: float = lerpf(0.39, 0.58, t)
		var pz: float = lerpf(0.20, 0.25, t)
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			ring.append(Vector3(sin(ang) * rx, py, pz + cos(ang) * rz))
			uv_r.append(Vector2(u * 2.0, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(0.0, py - 0.12, pz))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, false, false, false)
	_cache["kayak_skirt"] = m
	return m

static func get_kayak_blade_mesh() -> ArrayMesh:
	if _cache.has("kayak_blade"):
		return _cache["kayak_blade"]
	var nz: int = 12
	var na: int = 12
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)
		var px: float = lerpf(0.0, 0.52, t)
		var w_half: float = 0.02 + 0.098 * sin(pow(t, 0.68) * PI)
		var asym_off: float = 0.022 * sin(t * PI)
		var spoon_z: float = 0.028 * sin(t * PI)
		var thick: float = lerpf(0.018, 0.006, t)
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			var py: float = asym_off + sin(ang) * w_half
			var pz: float = spoon_z + cos(ang) * thick - 0.018 * pow(sin(ang), 2.0) * sin(t * PI)
			ring.append(Vector3(px, py, pz))
			uv_r.append(Vector2(u, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(px, asym_off, spoon_z))
	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, true, true, false)
	_cache["kayak_blade"] = m
	return m

# ==============================================================================
# 4. WHITEWATER HELMET — Sculpted Dome + Brow Visor Brim + Side Ear-Guards
# ==============================================================================

static func get_helmet_shell_mesh() -> ArrayMesh:
	if _cache.has("helmet_shell"):
		return _cache["helmet_shell"]
	var nz: int = 16
	var na: int = 24
	var rings: Array = []
	var uvs: Array = []
	var centers: Array = []
	for iz: int in range(nz):
		var t: float = float(iz) / float(nz - 1)
		var lat: float = lerpf(-0.18, PI * 0.49, t)
		var r_base: float = cos(lat) * 0.255
		var py: float = sin(lat) * 0.245
		var ring: Array = []
		var uv_r: Array = []
		for ia: int in range(na):
			var u: float = float(ia) / float(na)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var cz: float = cos(ang)
			var r_loc: float = r_base
			var y_loc: float = py
			if t < 0.34 and cz < -0.45:
				var visor_k: float = smoothstep(-0.45, -0.92, cz) * (1.0 - t / 0.34)
				r_loc += visor_k * 0.085
				y_loc += visor_k * 0.025
			if t < 0.28:
				var ear_k: float = pow(absf(sx), 2.5) * (1.0 - t / 0.28)
				var back_k: float = maxf(0.0, cz) * (1.0 - t / 0.28)
				y_loc -= ear_k * 0.045 + back_k * 0.035
				if cz < -0.35:
					y_loc += smoothstep(-0.35, -0.85, cz) * (1.0 - t / 0.28) * 0.055
			ring.append(Vector3(sx * r_loc * 0.96, y_loc, cz * r_loc * 1.04))
			uv_r.append(Vector2(u, t))
		rings.append(ring)
		uvs.append(uv_r)
		centers.append(Vector3(0.0, 0.04, 0.0))

	var m: ArrayMesh = _build_loft(rings, uvs, centers, true, false, true, false)
	_cache["helmet_shell"] = m
	return m
