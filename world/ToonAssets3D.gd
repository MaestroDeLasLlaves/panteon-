extends RefCounted
## Fabrica de mallas y materiales 3D cel-shaded estilo Zelda: Spirit Tracks compartidos en cache.

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}


static func mat(key: String, col: Color, roughness: float = 0.85, emit_energy: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.roughness = roughness
	m.metallic_specular = 0.15
	if alpha < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = alpha
	if emit_energy > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit_energy
	_mats[key] = m
	return m


static func _shadow_mat() -> StandardMaterial3D:
	if _mats.has("shadow_blob"):
		return _mats["shadow_blob"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.05, 0.07, 0.12, 0.42)
	m.no_depth_test = false
	_mats["shadow_blob"] = m
	return m


static func create_shadow_disc(radius: float = 0.40) -> MeshInstance3D:
	var key := "shadow_disc_%.2f" % radius
	var mesh: CylinderMesh
	if _meshes.has(key):
		mesh = _meshes[key]
	else:
		mesh = CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = 0.02
		mesh.radial_segments = 14
		_meshes[key] = mesh
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _shadow_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, 0.02, 0.0)
	return mi


static func _box_mesh(sz: Vector3) -> BoxMesh:
	var key := "box_%.2f_%.2f_%.2f" % [sz.x, sz.y, sz.z]
	if _meshes.has(key):
		return _meshes[key]
	var b := BoxMesh.new()
	b.size = sz
	_meshes[key] = b
	return b


static func _cyl_mesh(r_top: float, r_bot: float, h: float, segs: int = 8) -> CylinderMesh:
	var key := "cyl_%.2f_%.2f_%.2f_%d" % [r_top, r_bot, h, segs]
	if _meshes.has(key):
		return _meshes[key]
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	_meshes[key] = c
	return c


static func _sphere_mesh(r: float, h: float) -> SphereMesh:
	var key := "sph_%.2f_%.2f" % [r, h]
	if _meshes.has(key):
		return _meshes[key]
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 10
	s.rings = 6
	_meshes[key] = s
	return s


static func _prism_mesh(sz: Vector3) -> PrismMesh:
	var key := "prism_%.2f_%.2f_%.2f" % [sz.x, sz.y, sz.z]
	if _meshes.has(key):
		return _meshes[key]
	var p := PrismMesh.new()
	p.size = sz
	_meshes[key] = p
	return p


static func _add_part(parent: Node3D, mesh: Mesh, m_mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m_mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func build_village_house() -> Node3D:
	var root := Node3D.new()
	var m_grass := mat("house_grass", Color("#448a3a"), 0.94)
	var m_stone := mat("house_stone", Color("#736e64"), 0.90)
	var m_wall := mat("house_wall", Color("#dfd0b2"), 0.88)
	var m_timber := mat("house_timber", Color("#56351d"), 0.86)
	var m_roof := mat("house_roof", Color("#b8432b"), 0.82)
	var m_roof_trim := mat("house_roof_trim", Color("#8a2b18"), 0.86)
	var m_win := mat("house_win", Color("#ffbe4f"), 0.40, 0.55)
	var m_door := mat("house_door", Color("#784824"), 0.85)
	var m_flw1 := mat("house_flw1", Color("#e64848"), 0.8)
	var m_flw2 := mat("house_flw2", Color("#f4c430"), 0.8)

	# Base de cesped con zocalo de piedra
	_add_part(root, _box_mesh(Vector3(3.9, 0.08, 3.1)), m_grass, Vector3(0, 0.03, 0), Vector3.ZERO, false)
	_add_part(root, _box_mesh(Vector3(3.3, 0.22, 2.5)), m_stone, Vector3(0, 0.14, 0))

	# Paredes estuco crema + entramado de madera oscuro Spirit Tracks
	_add_part(root, _box_mesh(Vector3(3.1, 1.35, 2.3)), m_wall, Vector3(0, 0.92, 0))
	for sx in [-1.52, 1.52]:
		for sz in [-1.12, 1.12]:
			_add_part(root, _box_mesh(Vector3(0.20, 1.42, 0.20)), m_timber, Vector3(sx, 0.94, sz))
	_add_part(root, _box_mesh(Vector3(3.26, 0.18, 2.46)), m_timber, Vector3(0, 1.56, 0))
	_add_part(root, _box_mesh(Vector3(3.20, 0.12, 2.40)), m_timber, Vector3(0, 0.30, 0))

	# Puerta arqueada y ventanas luminosas en fachada sur (+Z)
	_add_part(root, _box_mesh(Vector3(0.68, 0.95, 0.12)), m_timber, Vector3(0, 0.72, 1.16))
	_add_part(root, _box_mesh(Vector3(0.52, 0.82, 0.14)), m_door, Vector3(0, 0.68, 1.17))
	for wx in [-0.95, 0.95]:
		_add_part(root, _box_mesh(Vector3(0.54, 0.54, 0.10)), m_timber, Vector3(wx, 0.96, 1.16))
		_add_part(root, _box_mesh(Vector3(0.38, 0.38, 0.12)), m_win, Vector3(wx, 0.96, 1.17))
		_add_part(root, _box_mesh(Vector3(0.56, 0.14, 0.22)), m_timber, Vector3(wx, 0.62, 1.24))
		_add_part(root, _box_mesh(Vector3(0.14, 0.12, 0.12)), m_flw1, Vector3(wx - 0.12, 0.72, 1.25), Vector3.ZERO, false)
		_add_part(root, _box_mesh(Vector3(0.14, 0.12, 0.12)), m_flw2, Vector3(wx + 0.12, 0.72, 1.25), Vector3.ZERO, false)

	# Tejado a dos aguas terracota orientado al frente (+Z) con viga cumbrera alineada
	_add_part(root, _prism_mesh(Vector3(2.95, 1.22, 3.78)), m_roof, Vector3(0, 2.22, 0), Vector3(0, 90, 0))
	_add_part(root, _box_mesh(Vector3(3.84, 0.14, 0.20)), m_timber, Vector3(0, 2.84, 0))
	_add_part(root, _box_mesh(Vector3(3.82, 0.10, 3.02)), m_roof_trim, Vector3(0, 1.62, 0))

	# Chimenea de piedra + humo suave
	_add_part(root, _box_mesh(Vector3(0.46, 1.35, 0.46)), m_stone, Vector3(1.05, 2.45, -0.52))
	_add_part(root, _box_mesh(Vector3(0.58, 0.14, 0.58)), m_stone, Vector3(1.05, 3.12, -0.52))

	var smoke := CPUParticles3D.new()
	smoke.position = Vector3(1.05, 3.24, -0.52)
	smoke.amount = 10
	smoke.lifetime = 1.8
	smoke.direction = Vector3(0.18, 1.0, -0.05)
	smoke.spread = 16.0
	smoke.gravity = Vector3(0.0, 0.12, 0.0)
	smoke.initial_velocity_min = 0.55
	smoke.initial_velocity_max = 0.95
	var sm_mesh := _sphere_mesh(0.14, 0.24)
	sm_mesh.material = mat("smoke_puff", Color(0.95, 0.95, 0.96, 0.58), 1.0, 0.0, 0.58)
	smoke.mesh = sm_mesh
	root.add_child(smoke)

	return root


static func build_bridge(horizontal: bool) -> Node3D:
	var root := Node3D.new()
	var m_plank := mat("bridge_plank", Color("#b07d4f"), 0.86)
	var m_post := mat("bridge_post", Color("#6a4224"), 0.84)

	# 7 tablones arqueados suavemente
	for i in range(-3, 4):
		var t := float(i) / 3.0
		var arch_y := 0.10 + (1.0 - t * t) * 0.16
		var pos := Vector3(float(i) * 0.34, arch_y, 0.0) if horizontal else Vector3(0.0, arch_y, float(i) * 0.34)
		var sz := Vector3(0.28, 0.10, 1.08) if horizontal else Vector3(1.08, 0.10, 0.28)
		_add_part(root, _box_mesh(sz), m_plank, pos)

	# Barandillas y postes
	if horizontal:
		for sz_side in [-0.52, 0.52]:
			_add_part(root, _box_mesh(Vector3(2.35, 0.09, 0.09)), m_post, Vector3(0, 0.52, sz_side))
			for px in [-1.05, 0.0, 1.05]:
				_add_part(root, _box_mesh(Vector3(0.12, 0.62, 0.12)), m_post, Vector3(px, 0.30, sz_side))
	else:
		for sx_side in [-0.52, 0.52]:
			_add_part(root, _box_mesh(Vector3(0.09, 0.09, 2.35)), m_post, Vector3(sx_side, 0.52, 0))
			for pz in [-1.05, 0.0, 1.05]:
				_add_part(root, _box_mesh(Vector3(0.12, 0.62, 0.12)), m_post, Vector3(sx_side, 0.30, pz))

	return root


static func build_ruin(variant: int) -> Node3D:
	var root := Node3D.new()
	var m_stone := mat("ruin_stone", Color("#7c878e"), 0.88)
	var m_moss := mat("ruin_moss", Color("#4e8752"), 0.90)

	_add_part(root, _box_mesh(Vector3(2.6, 0.20, 2.0)), m_stone, Vector3(0, 0.10, 0))
	_add_part(root, _box_mesh(Vector3(2.1, 0.06, 1.5)), m_moss, Vector3(0, 0.22, 0), Vector3.ZERO, false)

	for sx in [-0.88, 0.88]:
		var col_h := 1.45 if (variant % 2 == 0 or sx < 0) else 0.92
		_add_part(root, _cyl_mesh(0.22, 0.26, col_h, 8), m_stone, Vector3(sx, 0.20 + col_h * 0.5, -0.35))
	if variant % 2 == 0:
		_add_part(root, _box_mesh(Vector3(2.25, 0.26, 0.52)), m_stone, Vector3(0, 1.78, -0.35))
		_add_part(root, _box_mesh(Vector3(1.10, 0.08, 0.42)), m_moss, Vector3(-0.35, 1.94, -0.35), Vector3.ZERO, false)
	else:
		_add_part(root, _box_mesh(Vector3(0.85, 0.22, 0.44)), m_stone, Vector3(0.30, 0.30, 0.42), Vector3(0, 18, 0))
	return root


static func build_sinkhole(is_crystal: bool) -> Node3D:
	var root := Node3D.new()
	var m_rim := mat("sink_rim", Color("#565e68"), 0.90)
	var m_pit := mat("sink_pit", Color("#111722"), 0.95)
	_add_part(root, _cyl_mesh(1.18, 1.32, 0.18, 12), m_rim, Vector3(0, 0.08, 0))
	_add_part(root, _cyl_mesh(0.88, 0.88, 0.22, 12), m_pit, Vector3(0, 0.10, 0), Vector3.ZERO, false)
	if is_crystal:
		var m_crys := mat("sink_crys", Color("#5ce1e6"), 0.25, 1.25)
		for i in range(4):
			var a := float(i) * TAU / 4.0 + 0.3
			_add_part(root, _prism_mesh(Vector3(0.28, 0.65 + (i % 2) * 0.25, 0.28)), m_crys, Vector3(cos(a) * 0.42, 0.36, sin(a) * 0.42), Vector3(12, i * 70, 8))
	else:
		var m_pool := mat("sink_pool", Color("#2a6f97"), 0.22, 0.45, 0.85)
		_add_part(root, _cyl_mesh(0.82, 0.82, 0.06, 12), m_pool, Vector3(0, 0.20, 0), Vector3.ZERO, false)
	return root


static func build_boulder(sandstone: bool = false, scale_f: float = 1.0) -> Node3D:
	var root := Node3D.new()
	var m_rock := mat("boulder_sand" if sandstone else "boulder_grey", Color("#c9985b") if sandstone else Color("#7d8590"), 0.90)
	_add_part(root, _sphere_mesh(0.46 * scale_f, 0.68 * scale_f), m_rock, Vector3(0, 0.28 * scale_f, 0))
	_add_part(root, _sphere_mesh(0.32 * scale_f, 0.48 * scale_f), m_rock, Vector3(0.24 * scale_f, 0.20 * scale_f, 0.16 * scale_f))
	return root


static func build_fallen_log(is_stump: bool = false) -> Node3D:
	var root := Node3D.new()
	var m_bark := mat("log_bark", Color("#6b4423"), 0.88)
	var m_moss := mat("log_moss", Color("#589c46"), 0.88)
	if is_stump:
		_add_part(root, _cyl_mesh(0.30, 0.36, 0.48, 8), m_bark, Vector3(0, 0.24, 0))
		_add_part(root, _cyl_mesh(0.26, 0.26, 0.04, 8), mat("log_ring", Color("#d4a373"), 0.85), Vector3(0, 0.49, 0), Vector3.ZERO, false)
	else:
		_add_part(root, _cyl_mesh(0.22, 0.24, 1.15, 8), m_bark, Vector3(0, 0.20, 0), Vector3(0, 24, 90))
		_add_part(root, _box_mesh(Vector3(0.48, 0.10, 0.26)), m_moss, Vector3(-0.08, 0.38, 0.02), Vector3(0, 24, 0), false)
	return root


static func build_wildflowers(seed_val: int) -> Node3D:
	var root := Node3D.new()
	var m_leaf := mat("flw_leaf", Color("#4e9f3d"), 0.9, 0.0)
	var m_petals := mat("flw_col_%d" % (seed_val % 3), Color("#ffd166") if seed_val % 3 == 0 else (Color("#ff758f") if seed_val % 3 == 1 else Color("#bde0fe")), 0.6, 0.15)
	for i in range(3):
		var a := float(i) * TAU / 3.0 + float(seed_val) * 0.5
		var p := Vector3(cos(a) * 0.22, 0.08, sin(a) * 0.22)
		_add_part(root, _box_mesh(Vector3(0.14, 0.08, 0.14)), m_leaf, p, Vector3.ZERO, false)
		_add_part(root, _sphere_mesh(0.08, 0.10), m_petals, p + Vector3(0, 0.08, 0), Vector3.ZERO, false)
	return root


static func build_climb_access(access_type: String) -> Node3D:
	var root := Node3D.new()
	if access_type == "stone_stairs":
		var m_st := mat("climb_stairs", Color("#9aa2ab"), 0.88)
		for i in range(4):
			_add_part(root, _box_mesh(Vector3(0.85, 0.18, 0.28)), m_st, Vector3(0, 0.09 + i * 0.18, 0.36 - i * 0.22))
	elif access_type == "vines":
		var m_vine := mat("climb_vines", Color("#3b8c3e"), 0.88)
		for sx in [-0.24, 0.0, 0.24]:
			_add_part(root, _box_mesh(Vector3(0.11, 0.78, 0.08)), m_vine, Vector3(sx, 0.38, -0.44), Vector3.ZERO, false)
	else:
		var m_wood := mat("climb_ladder", Color("#8a542d"), 0.85)
		_add_part(root, _box_mesh(Vector3(0.09, 0.84, 0.09)), m_wood, Vector3(-0.24, 0.40, -0.44))
		_add_part(root, _box_mesh(Vector3(0.09, 0.84, 0.09)), m_wood, Vector3(0.24, 0.40, -0.44))
		for r in range(4):
			_add_part(root, _box_mesh(Vector3(0.50, 0.06, 0.06)), m_wood, Vector3(0, 0.14 + r * 0.19, -0.43), Vector3.ZERO, false)
	return root


static func build_waterfall(drop_h: float) -> Node3D:
	var root := Node3D.new()
	var m_wf := mat("waterfall_sheet", Color("#64dfdf"), 0.25, 0.35, 0.78)
	var m_foam := mat("waterfall_foam", Color("#f1faee"), 0.4, 0.3, 0.86)
	_add_part(root, _box_mesh(Vector3(0.92, maxf(0.45, drop_h), 0.14)), m_wf, Vector3(0, drop_h * 0.5, 0.02), Vector3.ZERO, false)
	_add_part(root, _cyl_mesh(0.44, 0.52, 0.12, 10), m_foam, Vector3(0, 0.06, 0.18), Vector3.ZERO, false)
	return root
