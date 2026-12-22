## Keersy River Race v0.3.3 Test Suite:
## Verifies sculpted 3D vessels & PBR textures (Log Flume, Rubber Duck, Kayak),
## detailed whitewater pilots & Pilot POV head-layer culling, Hook removed from buoy pools,
## whisper-quiet river ambience mix, Harrods Furniture Depository landmark on The Thames,
## solid Bridge Pier standstill collisions, and Main Menu v0.3.3 version strings.
extends SceneTree

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: " + msg)

func _initialize() -> void:
	print("=== v0.3.3 Vessels Overhaul, Harrods, Pier Collisions & Audio Mix Suite ===")
	_test_sculpted_vessels_and_textures()
	_test_pilot_and_pov_head_layer()
	_test_hook_removed_from_buoys()
	_test_water_cannon_powerup()
	_test_audio_mix_levels()
	_test_harrods_depository_on_thames()
	_test_bridge_pier_standstill_collision()
	_test_main_menu_v033()
	print("=== v0.3.3 Summary: %d passed, %d failed ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _mesh_stats(mi: MeshInstance3D) -> Dictionary:
	if mi == null or not (mi.mesh is ArrayMesh):
		return { "verts": 0, "tris": 0, "has_normals": false, "has_uvs": false }
	var am: ArrayMesh = mi.mesh as ArrayMesh
	if am.get_surface_count() == 0:
		return { "verts": 0, "tris": 0, "has_normals": false, "has_uvs": false }
	var arr: Array = am.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	return {
		"verts": v.size(),
		"tris": idx.size() / 3,
		"has_normals": n.size() == v.size() and v.size() > 0,
		"has_uvs": uv.size() == v.size() and v.size() > 0,
	}

func _test_sculpted_vessels_and_textures() -> void:
	print("[Sculpted 3D Vessels & PBR Textures]")
	var bark: Dictionary = VesselTextures.get_cedar_bark_maps()
	_check(bark.has("albedo") and bark.has("normal") and bark.has("roughness"), "Cedar bark PBR maps (albedo/normal/roughness) generated")
	var wood: Dictionary = VesselTextures.get_carved_wood_maps()
	_check(wood.has("albedo") and wood.has("normal"), "Carved inner wood PBR maps generated")
	var liv: Dictionary = VesselTextures.get_kayak_livery_maps()
	_check(liv.has("albedo") and liv.has("normal") and liv.has("roughness"), "Kayak racing livery PBR maps generated")

	# 1. Log Flume
	var lf: VesselVisual = VesselVisual.new()
	lf.setup(VesselRoster.LOG_FLUME)
	var lf_hull: MeshInstance3D = lf.get_node_or_null("Hull/LogOuterHull") as MeshInstance3D
	var lf_st: Dictionary = _mesh_stats(lf_hull)
	_check(int(lf_st["verts"]) >= 600 and int(lf_st["tris"]) >= 1000, "Log Flume outer ArrayMesh is high-detail (%d verts, %d tris)" % [lf_st["verts"], lf_st["tris"]])
	_check(bool(lf_st["has_normals"]) and bool(lf_st["has_uvs"]), "Log Flume outer ArrayMesh has valid normals & UVs")
	_check(lf.get_node_or_null("Hull/LogInnerTrough") != null, "Log Flume has carved interior trough")
	_check(lf.get_node_or_null("Hull/LogIronBandBow") != null and lf.get_node_or_null("Hull/LogIronBandStern") != null, "Log Flume has bow & stern forged-iron bands")
	_check(lf.get_node_or_null("Hull/LogBowMooringRing") != null, "Log Flume has bow mooring ring")
	_check(lf.get_node_or_null("Hull/LogGrabRailL") != null and lf.get_node_or_null("Hull/LogGrabRailR") != null, "Log Flume has side grab rails")
	lf.free()

	# 2. Rubber Duck
	var dk: VesselVisual = VesselVisual.new()
	dk.setup(VesselRoster.RUBBER_DUCK)
	var dk_hull: MeshInstance3D = dk.get_node_or_null("Hull/DuckBodyHull") as MeshInstance3D
	var dk_st: Dictionary = _mesh_stats(dk_hull)
	_check(int(dk_st["verts"]) >= 700 and int(dk_st["tris"]) >= 1200, "Rubber Duck body ArrayMesh is high-detail (%d verts, %d tris)" % [dk_st["verts"], dk_st["tris"]])
	_check(bool(dk_st["has_normals"]) and bool(dk_st["has_uvs"]), "Rubber Duck body ArrayMesh has valid normals & UVs")
	_check(dk.get_node_or_null("Hull/DuckNeckHead") != null, "Rubber Duck has sculpted S-neck & head")
	_check(dk.get_node_or_null("Hull/DuckWingL") != null and dk.get_node_or_null("Hull/DuckWingR") != null, "Rubber Duck has contoured left & right wings")
	_check(dk.get_node_or_null("Hull/DuckBill") != null, "Rubber Duck has sculpted orange bill")
	_check(dk.get_node_or_null("Hull/DuckEyeL") != null and dk.get_node_or_null("Hull/DuckEyeR") != null, "Rubber Duck has expressive eyes")
	var dk_mat: StandardMaterial3D = dk_hull.material_override as StandardMaterial3D
	_check(dk_mat != null and dk_mat.clearcoat_enabled and dk_mat.roughness <= 0.22, "Rubber Duck uses glossy clearcoat vinyl material")
	dk.free()

	# 3. Kayak
	var ky: VesselVisual = VesselVisual.new()
	ky.setup(VesselRoster.KAYAK)
	var ky_hull: MeshInstance3D = ky.get_node_or_null("Hull/KayakHull") as MeshInstance3D
	var ky_st: Dictionary = _mesh_stats(ky_hull)
	_check(int(ky_st["verts"]) >= 700 and int(ky_st["tris"]) >= 1200, "Kayak hull ArrayMesh is high-detail (%d verts, %d tris)" % [ky_st["verts"], ky_st["tris"]])
	_check(bool(ky_st["has_normals"]) and bool(ky_st["has_uvs"]), "Kayak hull ArrayMesh has valid normals & UVs")
	_check(ky.get_node_or_null("Hull/KayakCoaming") != null, "Kayak has molded elliptical cockpit coaming")
	_check(ky.get_node_or_null("Hull/KayakSpraySkirt") != null, "Kayak has black neoprene spray skirt")
	_check(ky.get_node_or_null("Hull/KayakDeckBungees") != null, "Kayak has front & rear crossed deck bungees")
	_check(ky.get_node_or_null("Hull/KayakSkegFin") != null, "Kayak has stern skeg fin")
	ky.free()

func _all_visuals_have_layer(node: Node, mask: int) -> bool:
	for c: Node in node.get_children():
		if c is VisualInstance3D and (c as VisualInstance3D).layers != mask:
			return false
		if not _all_visuals_have_layer(c, mask):
			return false
	return true

func _test_pilot_and_pov_head_layer() -> void:
	print("[Detailed Whitewater Pilot & Pilot POV Head Layer]")
	for vid: String in VesselRoster.STARTER_IDS:
		var v: VesselVisual = VesselVisual.new()
		v.setup(vid)
		v.set_head_owner_peer(1)
		_check(v.get_node_or_null("Racer/Torso/PFDVest") != null, "%s pilot has sculpted PFD life jacket" % vid)
		var head: Node3D = v.get_head_node()
		_check(head != null and head.get_node_or_null("HelmetShell") != null, "%s pilot has sculpted whitewater helmet" % vid)
		_check(head != null and head.get_node_or_null("WaterGoggles") != null, "%s pilot has wrap-around water goggles" % vid)
		var mask1: int = VesselVisual.head_layer_mask_for_peer(1)
		_check(_all_visuals_have_layer(head, mask1), "%s pilot head + helmet + goggles recursively on Pilot POV hidden layer" % vid)
		v.free()

func _test_hook_removed_from_buoys() -> void:
	print("[Hook Power-Up Removed from Buoy Pools]")
	var thames: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var thames_has_hook: bool = false
	for b: Dictionary in thames.get_powerup_buoys():
		if int(b["item_id"]) == VesselState.ITEM_HOOK:
			thames_has_hook = true
	_check(not thames_has_hook, "Thames power-up buoys never spawn Hook")

	var zam: ZambeziRiverFlowField = ZambeziRiverFlowField.new()
	var zam_has_hook: bool = false
	for b2: Dictionary in zam.get_powerup_buoys():
		if int(b2["item_id"]) == VesselState.ITEM_HOOK:
			zam_has_hook = true
	_check(not zam_has_hook, "Zambezi power-up buoys never spawn Hook")

func _test_water_cannon_powerup() -> void:
	print("[Bow Water Cannon Power-Up: 3D Nozzle, Blinding Blast & Dive Dodge]")
	var thames: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var wc_count: int = 0
	for b: Dictionary in thames.get_powerup_buoys():
		if int(b["item_id"]) == VesselState.ITEM_WATER_CANNON:
			wc_count += 1
	_check(wc_count >= 2, "Thames buoys spawn Bow Water Cannon (%d buoys)" % wc_count)

	var shooter: VesselState = VesselState.new()
	shooter.peer_id = 1
	shooter.position = Vector3(0.0, 0.0, 0.0)
	shooter.yaw = 0.0
	shooter.held_item = VesselState.ITEM_WATER_CANNON

	var victim: VesselState = VesselState.new()
	victim.peer_id = 2
	victim.position = Vector3(0.5, 0.0, -14.0)
	victim.velocity = Vector3(0.0, 0.0, -10.0)

	var vis: VesselVisual = VesselVisual.new()
	vis.setup(VesselRoster.KAYAK)
	vis.apply_state(shooter, null)
	var wc_rig: Node3D = vis.get_node_or_null("Hull/WaterCannonRig") as Node3D
	var wc_jet: Node3D = vis.get_node_or_null("Hull/WaterCannonRig/WaterJetBeam") as Node3D
	_check(wc_rig != null and wc_rig.visible, "Holding Water Cannon visibly mounts 3D bow WaterCannonRig")

	var fired: bool = PowerUpResolver.activate_item(shooter, { 1: shooter, 2: victim })
	_check(fired and shooter.held_item == VesselState.ITEM_NONE, "Water Cannon fires and consumes held item")
	_check(shooter.water_cannon_timer > 0.5, "Water Cannon activates jet firing timer")
	_check(victim.water_blind_timer >= 3.0, "Water Cannon soaks and blinds rival ahead (%.1f s)" % victim.water_blind_timer)
	vis.apply_state(shooter, null)
	_check(wc_jet != null and wc_jet.visible, "Firing Water Cannon shows 3D foaming WaterJetBeam")
	vis.free()

	shooter.held_item = VesselState.ITEM_WATER_CANNON
	var diver: VesselState = VesselState.new()
	diver.peer_id = 3
	diver.position = Vector3(0.0, 0.0, -12.0)
	diver.submerged = true
	PowerUpResolver.activate_item(shooter, { 1: shooter, 3: diver })
	_check(diver.water_blind_timer <= 0.0 and diver.dodge_popup_item == VesselState.ITEM_WATER_CANNON, "Submerged rival dodges Water Cannon blast cleanly")

func _test_audio_mix_levels() -> void:
	print("[v0.3.5 Gentle Splish-Splash Background: No Continuous River Noise Loop]")
	var sfx: SfxManager = SfxManager.new()
	root.add_child(sfx)
	var st: VesselState = VesselState.new()
	st.speed = 16.0
	sfx.update_ambience(1.0, st, null)
	var levels: Dictionary = sfx.get_ambience_levels()
	var riv_lv: float = float(levels.get("river_ambience", 1.0))
	# v0.3.5: the continuous river_ambience loop is retired entirely (level 0); background is discrete gentle laps.
	_check(riv_lv == 0.0, "v0.3.5: continuous river_ambience loop is retired (linear=%.3f)" % riv_lv)
	_check(sfx.is_gentle_lap_scheduler_active(), "v0.3.5: gentle splish-splash background scheduler is active")
	sfx.queue_free()

func tur_z(tur: Node3D) -> float:
	var dome: Node3D = tur.get_node_or_null("CupolaDome") as Node3D
	return dome.position.z if dome != null else -999.0

func _test_harrods_depository_on_thames() -> void:
	print("[Harrods Furniture Depository Landmark on The Thames]")
	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var mesh: ThamesRiverMesh = ThamesRiverMesh.new()
	root.add_child(mesh)
	mesh.build(field)
	var harrods: Node3D = mesh.get_node_or_null("ThamesRiversideScenery/HarrodsDepository") as Node3D
	_check(harrods != null, "HarrodsDepository landmark built on The Thames")
	if harrods != null:
		var lbl: Label3D = harrods.get_node_or_null("HarrodsSignLabel") as Label3D
		_check(lbl != null and lbl.text == "HARRODS", "HarrodsDepository has river-facing HARRODS signboard")
		var b1_s: float = field.get_bridge_positions_s()[1]
		var rs: RiverSample = field.sample_at(harrods.position)
		_check(rs.progress_s > b1_s + 20.0, "HarrodsDepository sits downstream of Hammersmith Bridge (s=%.1f > %.1f)" % [rs.progress_s, b1_s])
		# v0.3.4: twin domed cupola turrets on the cream right-hand wing
		var cream: Node3D = harrods.get_node_or_null("HarrodsCreamWing") as Node3D
		var brick: Node3D = harrods.get_node_or_null("HarrodsTerracottaWing") as Node3D
		_check(cream != null and brick != null, "HarrodsDepository has terracotta main wing + cream right-hand wing")
		var t_in: Node3D = harrods.get_node_or_null("HarrodsTurretInner") as Node3D
		var t_far: Node3D = harrods.get_node_or_null("HarrodsTurretFarRight") as Node3D
		_check(t_in != null and t_far != null, "HarrodsDepository has 2 domed cupola turrets on the right-hand wing")
		for tur: Node3D in [t_in, t_far]:
			if tur != null:
				_check(tur.get_node_or_null("CupolaDome") != null and tur.get_node_or_null("Flagpole") != null, "%s has rounded dome + flagpole" % tur.name)
				_check(tur_z(tur) > 0.0, "%s sits on the right-hand side of the building as seen from the river (z=%.1f)" % [tur.name, tur_z(tur)])
		if t_in != null and t_far != null:
			_check(tur_z(t_far) > tur_z(t_in) + 8.0, "Far-right turret stands at the far-right corner, inner turret at the wing junction")
	mesh.queue_free()

func _test_bridge_pier_standstill_collision() -> void:
	print("[Solid Bridge Pier Standstill Collision]")
	var field: ThamesRiverFlowField = ThamesRiverFlowField.new()
	var piers: Array = field.get_bridge_piers()
	_check(piers.size() == 4, "Thames exposes all 4 bridge river piers (2 Barnes + 2 Hammersmith)")
	var pier0: Dictionary = piers[0]
	var p_pos: Vector3 = pier0["pos"]
	var p_tan: Vector3 = pier0["tangent"]
	var hz: float = float(pier0["half_z"])
	var stats: VesselStats = VesselRoster.get_stats(VesselRoster.LOG_FLUME)
	var course: CourseConfig = CourseConfig.new()
	var wakes: WakeField = WakeField.new()
	var st: VesselState = VesselState.new()
	st.peer_id = 1
	# Place vessel 0.3 m upstream of pier0 charging straight into it at 14 m/s!
	st.position = p_pos - p_tan * (hz + stats.collision_radius + 0.15)
	st.position.y = field.sample_at(st.position).water_height
	st.yaw = atan2(-p_tan.x, -p_tan.z)
	st.velocity = p_tan * 14.0
	st.speed = 14.0
	var inp: VesselInput = VesselInput.create(1, 1.0, 0.0, 0.0, false, false, false, false, false)
	var hit_stopped: bool = false
	for t: int in range(12):
		inp.tick = t + 1
		st = VesselSimulation.step(st, inp, stats, field, wakes, course, 1.0 / 60.0)
		if VesselSimulation.horizontal_speed_of(st) < 2.2:
			hit_stopped = true
			break
	_check(hit_stopped, "Charging into a Thames bridge pier bounces the vessel to a standstill (spd=%.2f m/s)" % VesselSimulation.horizontal_speed_of(st))

func _test_main_menu_v033() -> void:
	print("[Main Menu v0.3.5 Badge]")
	var ps: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	var menu: Node = ps.instantiate()
	root.add_child(menu)
	if menu.get_node_or_null("VersionCornerBadge") == null and menu.has_method(&"_ready"):
		menu.call(&"_ready")
	var badge: Label = menu.get_node_or_null("VersionCornerBadge") as Label
	_check(badge != null and badge.text.contains("v0.3.5"), "MainMenu corner version badge shows v0.3.5")
	menu.free()
