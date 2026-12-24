## Fast static mesh batcher for mobile WebGL2 draw-call reduction (v0.4.2).
## Merges static MeshInstance3D subtrees into minimal vertex-colored ArrayMesh batches
## grouped by shading/transparency/shadow bucket, while preserving named contract nodes
## and non-mesh children (colliders, Label3D, lights, etc.).
class_name MeshBatcher
extends RefCounted

## Disables shadow casting on node and all GeometryInstance3D descendants.
static func disable_shadows_recursive(node: Node) -> void:
	if node == null:
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		disable_shadows_recursive(c)

## Batches eligible MeshInstance3D descendants under `root` into 1-3 merged ArrayMesh nodes.
## Options:
##   preserve_names (Array[String]): skip any node whose name is in this list (keeps it & its subtree intact)
##   keep_empty_names (Array[String]): allow merging meshes inside these nodes, but keep the empty Node3D shell
##   cast_shadow (int): SHADOW_CASTING_SETTING_ON (default) or SHADOW_CASTING_SETTING_OFF
##   detail_texture (Texture2D): optional subtle detail albedo_texture applied to opaque lit batches
##   uv_scale (Vector3): UV scale for detail_texture (default Vector3(2, 2, 2))
##   roughness (float): fallback roughness for merged opaque lit material (default 0.78)
##   batch_prefix (String): node name prefix (default "Batched")
static func batch_subtree(root: Node3D, opts: Dictionary = {}) -> Array[MeshInstance3D]:
	var created: Array[MeshInstance3D] = []
	if root == null:
		return created

	var preserve_set: Dictionary = {}
	for nm: Variant in opts.get("preserve_names", []):
		preserve_set[str(nm)] = true
	var keep_empty_set: Dictionary = {}
	for nm2: Variant in opts.get("keep_empty_names", []):
		keep_empty_set[str(nm2)] = true

	var cast_shadow_mode: int = int(opts.get("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
	var detail_tex: Texture2D = opts.get("detail_texture", null) as Texture2D
	var uv_scale: Vector3 = opts.get("uv_scale", Vector3(2.0, 2.0, 2.0))
	var default_rough: float = float(opts.get("roughness", 0.78))
	var prefix: String = str(opts.get("batch_prefix", "Batched"))

	# Buckets keyed by flags: "opaque", "opaque_culloff", "unshaded", "trans", "emissive"
	var buckets: Dictionary = {}
	var to_remove: Array[MeshInstance3D] = []

	_collect(root, Transform3D.IDENTITY, true, preserve_set, buckets, to_remove)

	if to_remove.is_empty():
		return created

	for mi: MeshInstance3D in to_remove:
		if is_instance_valid(mi):
			var p: Node = mi.get_parent()
			if p != null:
				p.remove_child(mi)
			mi.free()

	# Prune now-empty plain Node3D wrappers (never removing root, preserved, or keep_empty nodes).
	_prune_empty(root, true, preserve_set, keep_empty_set)

	for bkey: String in buckets.keys():
		var b: Dictionary = buckets[bkey]
		var verts: PackedVector3Array = b["verts"]
		if verts.is_empty():
			continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = b["norms"]
		arr[Mesh.ARRAY_TEX_UV] = b["uvs"]
		arr[Mesh.ARRAY_COLOR] = b["cols"]
		arr[Mesh.ARRAY_INDEX] = b["idx"]

		var am: ArrayMesh = ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = clampf(float(b["rough_sum"]) / maxf(float(b["rough_cnt"]), 1.0), 0.15, 0.96) if int(b["rough_cnt"]) > 0 else default_rough
		mat.metallic = clampf(float(b["metal_sum"]) / maxf(float(b["rough_cnt"]), 1.0), 0.0, 0.85) if int(b["rough_cnt"]) > 0 else 0.0

		var is_trans: bool = bkey.begins_with("trans")
		var is_unshaded: bool = bkey.find("unshaded") >= 0
		var is_culloff: bool = bkey.find("culloff") >= 0
		var is_emissive: bool = bkey.find("emissive") >= 0

		if is_trans:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		if is_unshaded:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if is_culloff:
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if is_emissive:
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.92, 0.72)
			mat.emission_energy_multiplier = 0.45
		if detail_tex != null and not is_trans and not is_unshaded and not is_emissive:
			mat.albedo_texture = detail_tex
			mat.uv1_scale = uv_scale

		var out_mi: MeshInstance3D = MeshInstance3D.new()
		out_mi.name = "%s_%s" % [prefix, bkey]
		out_mi.mesh = am
		out_mi.material_override = mat
		out_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if (is_trans or is_unshaded) else cast_shadow_mode
		root.add_child(out_mi)
		created.append(out_mi)

	return created

static func _collect(
	node: Node,
	parent_xform: Transform3D,
	is_root: bool,
	preserve_set: Dictionary,
	buckets: Dictionary,
	to_remove: Array[MeshInstance3D]
) -> void:
	if not is_root and preserve_set.has(node.name):
		return
	var local_xform: Transform3D = parent_xform
	if not is_root and node is Node3D:
		local_xform = parent_xform * (node as Node3D).transform

	if not is_root and node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.visible and mi.mesh != null and _can_merge_mesh(mi):
			_append_mesh(mi, local_xform, buckets)
			to_remove.append(mi)
			# Still recurse in case a MeshInstance3D had non-mesh or child MeshInstance3D nodes
			for ch: Node in mi.get_children():
				_collect(ch, local_xform, false, preserve_set, buckets, to_remove)
			return

	for c: Node in node.get_children():
		_collect(c, local_xform, false, preserve_set, buckets, to_remove)

static func _can_merge_mesh(mi: MeshInstance3D) -> bool:
	var m: Mesh = mi.mesh
	if m == null or m.get_surface_count() == 0:
		return false
	for s: int in range(m.get_surface_count()):
		var mat: Material = mi.material_override if mi.material_override != null else m.surface_get_material(s)
		if mat != null:
			if not (mat is StandardMaterial3D):
				return false
			var sm: StandardMaterial3D = mat as StandardMaterial3D
			if sm.albedo_texture != null:
				return false
	return true

static func _get_bucket(buckets: Dictionary, key: String) -> Dictionary:
	if not buckets.has(key):
		buckets[key] = {
			"verts": PackedVector3Array(),
			"norms": PackedVector3Array(),
			"uvs": PackedVector2Array(),
			"cols": PackedColorArray(),
			"idx": PackedInt32Array(),
			"rough_sum": 0.0,
			"metal_sum": 0.0,
			"rough_cnt": 0,
		}
	return buckets[key]

static func _append_mesh(mi: MeshInstance3D, xform: Transform3D, buckets: Dictionary) -> void:
	var m: Mesh = mi.mesh
	var flip_winding: bool = xform.basis.determinant() < 0.0
	var norm_basis: Basis = xform.basis.inverse().transposed()
	for s: int in range(m.get_surface_count()):
		var mat: Material = mi.material_override if mi.material_override != null else m.surface_get_material(s)
		var sm: StandardMaterial3D = mat as StandardMaterial3D
		var col: Color = sm.albedo_color if sm != null else Color.WHITE
		var use_vcol: bool = sm != null and sm.vertex_color_use_as_albedo
		var is_trans: bool = sm != null and (sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or col.a < 0.99)
		var is_unshaded: bool = sm != null and sm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		var is_culloff: bool = sm != null and sm.cull_mode == BaseMaterial3D.CULL_DISABLED
		var is_emissive: bool = sm != null and sm.emission_enabled

		var key: String = "trans" if is_trans else "opaque"
		if is_unshaded:
			key += "_unshaded"
		if is_emissive:
			key += "_emissive"
		if is_culloff:
			key += "_culloff"

		var b: Dictionary = _get_bucket(buckets, key)
		if sm != null:
			b["rough_sum"] = float(b["rough_sum"]) + sm.roughness
			b["metal_sum"] = float(b["metal_sum"]) + sm.metallic
			b["rough_cnt"] = int(b["rough_cnt"]) + 1

		var arrays: Array = m.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if src_v.is_empty():
			continue
		var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var src_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var src_c: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var src_i: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

		var dst_v: PackedVector3Array = b["verts"]
		var dst_n: PackedVector3Array = b["norms"]
		var dst_uv: PackedVector2Array = b["uvs"]
		var dst_c: PackedColorArray = b["cols"]
		var dst_i: PackedInt32Array = b["idx"]

		var base_idx: int = dst_v.size()
		var n_verts: int = src_v.size()
		var has_n: bool = src_n.size() == n_verts
		var has_uv: bool = src_uv.size() == n_verts
		var has_c: bool = use_vcol and src_c.size() == n_verts

		for i: int in range(n_verts):
			var tv: Vector3 = xform * src_v[i]
			dst_v.append(tv)
			if has_n:
				var tn: Vector3 = (norm_basis * src_n[i]).normalized()
				dst_n.append(-tn if flip_winding else tn)
			else:
				dst_n.append(Vector3.UP)
			if has_uv:
				dst_uv.append(src_uv[i])
			else:
				dst_uv.append(Vector2(tv.x * 0.25, tv.z * 0.25))
			dst_c.append(src_c[i] * col if has_c else col)

		if not src_i.is_empty():
			var ic: int = src_i.size()
			var j: int = 0
			while j + 2 < ic:
				if flip_winding:
					dst_i.append(base_idx + src_i[j])
					dst_i.append(base_idx + src_i[j + 2])
					dst_i.append(base_idx + src_i[j + 1])
				else:
					dst_i.append(base_idx + src_i[j])
					dst_i.append(base_idx + src_i[j + 1])
					dst_i.append(base_idx + src_i[j + 2])
				j += 3
		else:
			var j: int = 0
			while j + 2 < n_verts:
				if flip_winding:
					dst_i.append(base_idx + j)
					dst_i.append(base_idx + j + 2)
					dst_i.append(base_idx + j + 1)
				else:
					dst_i.append(base_idx + j)
					dst_i.append(base_idx + j + 1)
					dst_i.append(base_idx + j + 2)
				j += 3

		b["verts"] = dst_v
		b["norms"] = dst_n
		b["uvs"] = dst_uv
		b["cols"] = dst_c
		b["idx"] = dst_i

static func _prune_empty(node: Node, is_root: bool, preserve_set: Dictionary, keep_empty_set: Dictionary) -> void:
	var children: Array[Node] = node.get_children()
	for c: Node in children:
		if preserve_set.has(c.name):
			continue
		_prune_empty(c, false, preserve_set, keep_empty_set)
		if not keep_empty_set.has(c.name) and c.get_child_count() == 0 and c.get_class() == "Node3D":
			node.remove_child(c)
			c.free()
