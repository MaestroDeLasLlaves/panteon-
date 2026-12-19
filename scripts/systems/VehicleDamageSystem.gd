class_name VehicleDamageSystem
extends Node
## Sistema físico de deformación y rotura por choques estilo GTA V:
## - Deforma vértices reales de la carrocería alrededor del punto de impacto (aislando cada vehículo).
## - Rompe lunas/cristales (`Windshield`, `Door_*` glass) con partículas y sonido sintetizado.
## - Destruye faros independientes (`Headlight_L`/`R`, `Taillight_L`/`R`) y apaga su `SpotLight3D`.
## - Desuelda, descuelga y desprende `Bumper_F`, `Bumper_R` y abre `Hood`/`Door_*` con física real.
## - Emite humo de radiador (solo cerca de cámara < 85 m) y degrada potencia mecánica.

signal damage_changed(summary: Dictionary)

const DEFORM_SKIP := [
	"glass", "windshield", "interior", "seat", "headliner", "dash", "mdt",
	"ecg", "cage", "tire", "rim", "brake", "chrome", "plate", "led_", "lbbase",
]

var vehicle: Node3D
var model_root: Node3D
var engine_hp := 1.0
var front_hp := 1.0
var rear_hp := 1.0
var side_l_hp := 1.0
var side_r_hp := 1.0
var broken_lights := {"FL": false, "FR": false, "RL": false, "RR": false}
var broken_glass := {"Windshield": false, "RearGlass": false, "Door_FL": false, "Door_FR": false}
var detached_parts := {}
var headlight_nodes: Array[SpotLight3D] = []

var _part_state := {}        # node_name -> {hp, loose, detached, orig_pos, orig_rot}
var _cloned_meshes := {}     # MeshInstance3D -> true
var _smoke: CPUParticles3D
var _smoke_mat: StandardMaterial3D
var _shatter_mat: StandardMaterial3D
var _dark_bulb_mat: StandardMaterial3D
var _bounds := AABB(Vector3(-1.0, 0.0, -2.5), Vector3(2.0, 2.0, 5.0))
var _smoke_check_t := 0.0

static var _glass_sfx: AudioStreamWAV
static var _metal_sfx: AudioStreamWAV


func setup(veh: Node3D, mod: Node3D, spots: Array[SpotLight3D] = []) -> void:
	vehicle = veh
	model_root = mod
	headlight_nodes = spots
	_bounds = _compute_model_bounds(mod)
	for p in ["Bumper_F", "Bumper_R", "Hood", "Trunk", "Door_FL", "Door_FR", "Door_RL", "Door_RR"]:
		var n := mod.find_child(p, true, false) as Node3D
		if n != null:
			_part_state[p] = {
				"node": n, "hp": 1.0, "loose": false, "detached": false,
				"orig_pos": n.position, "orig_rot": n.rotation,
			}


func engine_power_factor() -> float:
	if engine_hp <= 0.05:
		return 0.0
	if engine_hp < 0.65:
		return lerpf(0.32, 0.92, clampf((engine_hp - 0.05) / 0.60, 0.0, 1.0))
	return 1.0


func summary() -> Dictionary:
	return {
		"engine_hp": snappedf(engine_hp, 0.01),
		"front_hp": snappedf(front_hp, 0.01),
		"rear_hp": snappedf(rear_hp, 0.01),
		"broken_lights": broken_lights.duplicate(),
		"broken_glass": broken_glass.duplicate(),
		"detached_parts": detached_parts.keys(),
		"smoke_active": _smoke != null and _smoke.emitting,
	}


func apply_impact(world_pos: Vector3, world_dir: Vector3, impulse: float) -> void:
	if model_root == null or not is_instance_valid(model_root) or impulse < 3.5:
		return
	var local_hit := model_root.to_local(world_pos)
	var local_dir := (model_root.global_transform.basis.inverse() * world_dir).normalized()
	if local_dir.length_squared() < 0.1:
		local_dir = -local_hit.normalized()
	var dmg := clampf((impulse - 3.0) / 18.0, 0.08, 1.0)
	var radius := lerpf(0.65, 1.65, clampf(impulse / 25.0, 0.0, 1.0))

	# 1. Zona de impacto y degradación mecánica
	var z_norm := local_hit.z / maxf(_bounds.size.z * 0.5, 1.0)
	var x_norm := local_hit.x / maxf(_bounds.size.x * 0.5, 0.8)
	if z_norm < -0.35:
		front_hp = maxf(0.0, front_hp - dmg * 0.55)
		engine_hp = maxf(0.0, engine_hp - dmg * 0.45)
		_damage_part("Bumper_F", dmg * 1.15, local_dir, impulse)
		if dmg > 0.35 or front_hp < 0.55:
			_damage_part("Hood", dmg * 0.80, local_dir, impulse)
		if x_norm <= 0.18:
			_break_lamp("FL", "Headlight_L", 0, local_hit, dmg)
		if x_norm >= -0.18:
			_break_lamp("FR", "Headlight_R", 1, local_hit, dmg)
		if local_hit.y > _bounds.size.y * 0.48 and (dmg > 0.42 or engine_hp < 0.55):
			_shatter_glass_node("Windshield", dmg)
	elif z_norm > 0.35:
		rear_hp = maxf(0.0, rear_hp - dmg * 0.55)
		_damage_part("Bumper_R", dmg * 1.15, local_dir, impulse)
		if dmg > 0.42:
			_damage_part("Trunk", dmg * 0.70, local_dir, impulse)
		if x_norm <= 0.18:
			_break_lamp("RL", "Taillight_L", -1, local_hit, dmg)
		if x_norm >= -0.18:
			_break_lamp("RR", "Taillight_R", -1, local_hit, dmg)
		if local_hit.y > _bounds.size.y * 0.48 and dmg > 0.45:
			_shatter_glass_node("RearGlass", dmg)
	else:
		if local_hit.x < 0.0:
			side_l_hp = maxf(0.0, side_l_hp - dmg * 0.5)
			_damage_part("Door_FL" if local_hit.z < 0.2 else "Door_RL", dmg * 0.9, local_dir, impulse)
			if dmg > 0.38:
				_shatter_glass_node("Door_FL", dmg)
		else:
			side_r_hp = maxf(0.0, side_r_hp - dmg * 0.5)
			_damage_part("Door_FR" if local_hit.z < 0.2 else "Door_RR", dmg * 0.9, local_dir, impulse)
			if dmg > 0.38:
				_shatter_glass_node("Door_FR", dmg)

	# 2. Deformación física de vértices en carrocería (`Chassis`, `Bumper_*`, `Hood`, `Door_*`, `Trunk`)
	var center_band := clampf(_bounds.size.x * 0.26, 0.35, 0.55)
	_deform_meshes(world_pos, world_dir, radius, dmg, center_band)

	# 3. Efectos: sonido metálico, chispas/humo motor
	_play_metal_crash(world_pos, impulse)
	_update_engine_smoke()
	damage_changed.emit(summary())


func _deform_meshes(world_pos: Vector3, world_dir: Vector3, radius: float, strength: float, safe_x: float) -> void:
	var r2 := radius * radius
	var max_disp := lerpf(0.06, 0.25, strength)
	var mdt := MeshDataTool.new()
	for child in model_root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if not mi.visible or mi.mesh == null:
			continue
		var nlow := mi.name.to_lower()
		if nlow.begins_with("wheel_") or nlow.contains("light") or nlow.contains("windshield") or nlow.contains("glass") or nlow.contains("decal"):
			continue
		var inv := mi.global_transform.affine_inverse()
		var hit_m := inv * world_pos
		var dir_m := (inv.basis * world_dir).normalized()
		if dir_m.length_squared() < 0.1:
			dir_m = -hit_m.normalized()
		# Comprobación rápida AABB antes de duplicar malla
		var bb := mi.get_aabb().grow(radius)
		if not bb.has_point(hit_m):
			continue
		if not _cloned_meshes.has(mi):
			mi.mesh = mi.mesh.duplicate()
			_cloned_meshes[mi] = true
		var am := mi.mesh as ArrayMesh
		if am == null:
			# Convertir PrimitiveMesh u otro a ArrayMesh
			var st_conv := SurfaceTool.new()
			var built := ArrayMesh.new()
			for s_i in mi.mesh.get_surface_count():
				st_conv.create_from(mi.mesh, s_i)
				st_conv.commit(built)
			mi.mesh = built
			am = built
		var to_model := model_root.global_transform.affine_inverse() * mi.global_transform
		var m_dirty := false
		for s in range(am.get_surface_count() - 1, -1, -1):
			var mat := am.surface_get_material(s)
			var mname := String(mat.resource_name).to_lower() if mat != null else ""
			var skip := false
			for tok in DEFORM_SKIP:
				if mname.contains(tok):
					skip = true
					break
			if skip:
				continue
			if mdt.create_from_surface(am, s) != OK:
				continue
			var touched: PackedInt32Array = PackedInt32Array()
			for vi in mdt.get_vertex_count():
				var v := mdt.get_vertex(vi)
				var d2 := v.distance_squared_to(hit_m)
				if d2 >= r2:
					continue
				var w := pow(1.0 - sqrt(d2) / radius, 1.85)
				var crumple := sin(v.x * 22.0 + v.z * 17.0) * 0.025 + cos(v.y * 19.0) * 0.015
				var nv := v + dir_m * (max_disp * w) + Vector3(0.0, crumple * w, crumple * 0.5 * w)
				# Proteger núcleo del habitáculo para no tapar asientos/cámara
				var v_root := to_model * nv
				if v_root.z > -1.0 and v_root.z < 1.0 and absf(v_root.x) < safe_x and v_root.y > 0.35:
					nv = v.lerp(nv, 0.25)
				mdt.set_vertex(vi, nv)
				touched.append(vi)
			if not touched.is_empty():
				for vi in touched:
					var nsum := Vector3.ZERO
					for fi in mdt.get_vertex_faces(vi):
						nsum += mdt.get_face_normal(fi)
					if nsum.length_squared() > 0.0001:
						mdt.set_vertex_normal(vi, nsum.normalized())
				am.surface_remove(s)
				mdt.commit_to_surface(am)
				m_dirty = true
			mdt.clear()
		if m_dirty:
			am.emit_changed()


func _damage_part(pname: String, dmg: float, local_dir: Vector3, impulse: float) -> void:
	if not _part_state.has(pname):
		return
	var st: Dictionary = _part_state[pname]
	if bool(st.detached):
		return
	st.hp = maxf(0.0, float(st.hp) - dmg)
	var n := st.node as Node3D
	if n == null or not is_instance_valid(n):
		return
	# Desprendimiento físico real para paragolpes/capó en colisión severa
	if (pname == "Bumper_F" or pname == "Bumper_R") and (float(st.hp) <= 0.12 or impulse >= 17.0):
		_detach_debris(pname, st, local_dir, impulse)
		return
	# Descolgado / desencaje visible
	if float(st.hp) < 0.72 and not bool(st.loose):
		st.loose = true
	if bool(st.loose):
		var sev := 1.0 - float(st.hp)
		if pname.begins_with("Bumper"):
			n.position = (st.orig_pos as Vector3) + Vector3(local_dir.x * 0.06, -0.09 * sev, local_dir.z * 0.06)
			n.rotation = (st.orig_rot as Vector3) + Vector3(0.22 * sev if pname == "Bumper_F" else -0.22 * sev, 0.0, signf(local_dir.x + 0.01) * 0.16 * sev)
		elif pname == "Hood":
			n.rotation = (st.orig_rot as Vector3) + Vector3(deg_to_rad(lerpf(8.0, 26.0, sev)), 0.0, signf(local_dir.x) * 0.06 * sev)
		elif pname == "Trunk":
			n.rotation = (st.orig_rot as Vector3) + Vector3(deg_to_rad(-lerpf(10.0, 28.0, sev)), 0.0, 0.0)
		elif pname.begins_with("Door"):
			var sx := -1.0 if pname.ends_with("L") else 1.0
			n.rotation = (st.orig_rot as Vector3) + Vector3(0.0, deg_to_rad(sx * lerpf(6.0, 20.0, sev)), 0.03 * sx)


func _detach_debris(pname: String, st: Dictionary, local_dir: Vector3, impulse: float) -> void:
	var n := st.node as Node3D
	st.detached = true
	detached_parts[pname] = true
	var parent_world := vehicle.get_parent() if vehicle != null else model_root.get_parent()
	if n is MeshInstance3D and parent_world != null and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var rb := RigidBody3D.new()
		rb.name = "Debris_" + pname
		rb.mass = 18.0
		rb.collision_layer = 0
		rb.collision_mask = 1
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		rb.add_child(copy)
		var bb := mi.get_aabb()
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(maxf(bb.size.x, 0.2), maxf(bb.size.y, 0.15), maxf(bb.size.z, 0.2))
		cs.shape = bx
		cs.position = bb.get_center()
		rb.add_child(cs)
		parent_world.add_child(rb)
		rb.global_transform = mi.global_transform
		var world_push := (model_root.global_transform.basis * local_dir).normalized()
		rb.linear_velocity = Vector3(-world_push.x * 2.5, 2.4 + clampf(impulse * 0.15, 0.0, 3.0), -world_push.z * 2.5)
		rb.angular_velocity = Vector3(randf_range(-3.0, 3.0), randf_range(-4.0, 4.0), randf_range(-2.5, 2.5))
		get_tree().create_timer(16.0).timeout.connect(func():
			if is_instance_valid(rb):
				rb.queue_free())
	n.visible = false


func _break_lamp(key: String, node_name: String, spot_idx: int, local_hit: Vector3, dmg: float) -> void:
	if bool(broken_lights.get(key, false)):
		return
	var lamp := model_root.find_child(node_name, true, false) as MeshInstance3D
	if lamp == null:
		return
	var d := lamp.position.distance_to(local_hit)
	if dmg < 0.22 and d > 1.35:
		return
	broken_lights[key] = true
	if _dark_bulb_mat == null:
		_dark_bulb_mat = StandardMaterial3D.new()
		_dark_bulb_mat.albedo_color = Color("#121316")
		_dark_bulb_mat.roughness = 0.85
		_dark_bulb_mat.metallic = 0.25
		_dark_bulb_mat.emission_enabled = false
	for s in lamp.mesh.get_surface_count():
		var m := lamp.get_active_material(s)
		var mname := String(m.resource_name).to_lower() if m != null else ""
		if mname.contains("glass"):
			lamp.set_surface_override_material(s, _cracked_glass_mat())
		elif mname.contains("headlight") or mname.contains("drl") or mname.contains("taillight") or mname.contains("indicator"):
			lamp.set_surface_override_material(s, _dark_bulb_mat)
	if spot_idx >= 0 and spot_idx < headlight_nodes.size():
		var sp := headlight_nodes[spot_idx]
		if is_instance_valid(sp):
			sp.light_energy = 0.0
			sp.set_meta("broken", true)
	_spawn_glass_burst(lamp.global_position, 10)
	_play_glass_shatter(lamp.global_position)


func _shatter_glass_node(node_name: String, dmg: float) -> void:
	if bool(broken_glass.get(node_name, false)):
		return
	var node := model_root.find_child(node_name, true, false)
	if node == null or not (node is MeshInstance3D):
		return
	var mi := node as MeshInstance3D
	broken_glass[node_name] = true
	if mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			var mname := String(m.resource_name).to_lower() if m != null else ""
			if mname.contains("glass") or mname.contains("windshield"):
				if dmg > 0.72 and node_name == "Windshield":
					mi.visible = false
				else:
					mi.set_surface_override_material(s, _cracked_glass_mat())
	_spawn_glass_burst(mi.global_position, 18)
	_play_glass_shatter(mi.global_position)


func _cracked_glass_mat() -> StandardMaterial3D:
	if _shatter_mat == null:
		_shatter_mat = StandardMaterial3D.new()
		_shatter_mat.albedo_color = Color(0.76, 0.85, 0.90, 0.56)
		_shatter_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shatter_mat.roughness = 0.72
		_shatter_mat.metallic = 0.15
	return _shatter_mat


func _spawn_glass_burst(at_world: Vector3, count: int) -> void:
	var root := vehicle.get_parent() if vehicle != null else model_root.get_parent()
	if root == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = count
	p.lifetime = 0.9
	p.direction = Vector3(0.0, 0.5, 0.0)
	p.spread = 80.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.5
	p.gravity = Vector3(0.0, -9.8, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.055, 0.012, 0.045)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.90, 0.96, 0.82)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.1
	bm.material = mat
	p.mesh = bm
	root.add_child(p)
	p.global_position = at_world
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free())


func _update_engine_smoke() -> void:
	if engine_hp >= 0.65:
		return
	if _smoke == null:
		_smoke = CPUParticles3D.new()
		_smoke.name = "EngineSmoke"
		_smoke.amount = 18
		_smoke.lifetime = 1.6
		_smoke.position = Vector3(0.0, _bounds.position.y + _bounds.size.y * 0.46, -_bounds.size.z * 0.36)
		_smoke.direction = Vector3(0.14, 1.0, 0.06)
		_smoke.spread = 28.0
		_smoke.gravity = Vector3(0.18, 1.25, 0.08)
		_smoke.initial_velocity_min = 0.55
		_smoke.initial_velocity_max = 1.45
		var sm := SphereMesh.new()
		sm.radius = 0.14
		sm.height = 0.24
		sm.radial_segments = 8
		sm.rings = 4
		_smoke_mat = StandardMaterial3D.new()
		_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke_mat.roughness = 0.96
		sm.material = _smoke_mat
		_smoke.mesh = sm
		model_root.add_child(_smoke)
	var dark := engine_hp < 0.32
	_smoke_mat.albedo_color = Color(0.18, 0.19, 0.21, 0.36) if dark else Color(0.76, 0.78, 0.80, 0.26)
	_smoke.emitting = true


func _process(delta: float) -> void:
	if _smoke == null:
		return
	_smoke_check_t -= delta
	if _smoke_check_t > 0.0:
		return
	_smoke_check_t = 0.35
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := model_root.global_position.distance_to(cam.global_position)
	_smoke.emitting = d < 85.0 and engine_hp < 0.65


func _compute_model_bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var bb: AABB = xf * mi.get_aabb()
		if first:
			out = bb
			first = false
		else:
			out = out.merge(bb)
	return out if not first else AABB(Vector3(-1.0, 0.0, -2.5), Vector3(2.0, 2.0, 5.0))


func _play_metal_crash(pos: Vector3, impulse: float) -> void:
	if _metal_sfx == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 202
		var data := PackedByteArray()
		data.resize(22050)
		var low := 0.0
		for i in 11025:
			var t := float(i) / 22050.0
			low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.22)
			var crunch := sin(TAU * 62.0 * t) * 0.75 + sin(TAU * 138.0 * t) * 0.35
			var v := (low * 1.4 + crunch + rng.randf_range(-0.3, 0.3) * exp(-t * 25.0)) * exp(-t * 10.5)
			data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
		_metal_sfx = AudioStreamWAV.new()
		_metal_sfx.format = AudioStreamWAV.FORMAT_16_BITS
		_metal_sfx.mix_rate = 22050
		_metal_sfx.data = data
	_play_one_shot(_metal_sfx, pos, clampf(impulse - 9.0, -8.0, 4.0))


func _play_glass_shatter(pos: Vector3) -> void:
	if _glass_sfx == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 307
		var data := PackedByteArray()
		data.resize(16000)
		for i in 8000:
			var t := float(i) / 22050.0
			var hi := sin(TAU * (2400.0 + sin(t * 95.0) * 650.0) * t) * 0.35 + sin(TAU * 3850.0 * t) * 0.25
			var crackle := rng.randf_range(-1.0, 1.0) * exp(-t * 18.0)
			var burst := crackle * 0.75 + hi * exp(-t * 14.0)
			data.encode_s16(i * 2, int(clampf(burst, -1.0, 1.0) * 28000.0))
		_glass_sfx = AudioStreamWAV.new()
		_glass_sfx.format = AudioStreamWAV.FORMAT_16_BITS
		_glass_sfx.mix_rate = 22050
		_glass_sfx.data = data
	_play_one_shot(_glass_sfx, pos, -2.0)


func _play_one_shot(stream: AudioStream, pos: Vector3, vol_db: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var ap := AudioStreamPlayer3D.new()
	ap.stream = stream
	ap.volume_db = vol_db
	ap.max_distance = 75.0
	add_child(ap)
	ap.global_position = pos
	ap.finished.connect(ap.queue_free)
	ap.play()
