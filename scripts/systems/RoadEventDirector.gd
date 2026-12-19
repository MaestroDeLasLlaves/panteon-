class_name RoadEventDirector
extends Node
## Director de eventos viales y urbanos dinámicos: accidentes ya ocurridos, obras con maquinaria y
## operarios, calles cortadas / carreteras sin terminar con New Jersey y edificios en obra con grúas
## y andamios en MultiMeshInstance3D. Integrado con el tráfico IA y con streaming por distancia (< 1.5 ms/frame).

const ACTIVATE_DIST := 220.0
const DESPAWN_DIST := 275.0
const NEAR_FX_DIST := 95.0
const MAX_LOCAL_EVENTS := 36

var world: WorldBuilder
var player: Node3D
var stops: TrafficStopManager
var traffic: TrafficAI

var events: Array[Dictionary] = []     # catálogo planificado (coordenadas + estado instanciado)
var hazards: Array[Dictionary] = []    # eventos activos o cercanos que afectan al tráfico
var _planned_regions := {}             # Vector2i -> true
var _planned_home := false
var _next_id := 1
var _rng := RandomNumberGenerator.new()
var _poll_t := 0.0
var _fx_t := 0.0
var _rotors: Array = []    # {node: Node3D, speed: float}
var _beacons: Array = []
var _smokes: Array = []
var _event_npcs: Array = []
var _mats := {}
var _meshes := {}


func setup(w: WorldBuilder, p: Node3D, st: TrafficStopManager, tr: TrafficAI) -> void:
	world = w
	player = p
	stops = st
	traffic = tr
	add_to_group("road_events")
	_rng.seed = int(w.world_seed) ^ 0x4E5601
	_plan_home_events()
	if world.chunks != null and world.chunks.roads != null:
		_plan_region(Vector2i.ZERO)
		for rx in range(-1, 2):
			for rz in range(-1, 2):
				_plan_region(Vector2i(rx, rz))
	_refresh_hazards()
	# pre-instanciar los eventos inmediatos alrededor del punto de aparición
	_stream_step(true)


func hazards_near(pos: Vector3, max_d: float = 80.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var max_sq := max_d * max_d
	for h: Dictionary in hazards:
		if (h.pos as Vector3).distance_squared_to(pos) <= max_sq:
			out.append(h)
	return out


func is_road_blocked(road: Dictionary) -> bool:
	var rpts: PackedVector3Array = road.pts
	if rpts.size() < 2:
		return false
	for h: Dictionary in hazards:
		if int(h.blocked_lane) == 0 and (h.get("road") == road or _near_poly(h.pos, rpts, 9.0)):
			return true
	return false


static func _near_poly(pos: Vector3, pts: PackedVector3Array, radius: float) -> bool:
	var r_sq := radius * radius
	var p2 := Vector2(pos.x, pos.z)
	for i in range(0, pts.size(), 2):
		if Vector2(pts[i].x, pts[i].z).distance_squared_to(p2) <= r_sq:
			return true
	return false


# ---------------------------------------------------------------- materiales y mallas compartidas
func _mat(key: String, col: Color, rough: float = 0.7, metal: float = 0.0, glow: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.roughness = rough
	m.metallic = metal
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	_mats[key] = m
	return m


func _box_mesh(key: String, size: Vector3) -> BoxMesh:
	if _meshes.has(key):
		return _meshes[key]
	var bm := BoxMesh.new()
	bm.size = size
	_meshes[key] = bm
	return bm


func _cyl_mesh(key: String, r: float, h: float, segs: int = 12) -> CylinderMesh:
	if _meshes.has(key):
		return _meshes[key]
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = segs
	_meshes[key] = cm
	return cm


func _near_rail(p: Vector3, margin: float = 28.0) -> bool:
	if world == null or world.chunks == null or world.chunks.roads == null:
		return false
	var roads := world.chunks.roads
	for s in roads._hash.get(Vector2i(floori(p.x / RoadNetworkGenerator.CELL), floori(p.z / RoadNetworkGenerator.CELL)), []):
		if int(s[4]) != RailwayNetworkGenerator.LEVEL:
			continue
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
		if q.distance_to(Vector2(p.x, p.z)) < margin:
			return true
	for j: Dictionary in roads.junctions:
		if String(j.kind) == "rail" and (j.pos as Vector3).distance_to(p) < margin:
			return true
	return false


# ---------------------------------------------------------------- planificación determinista
func _plan_home_events() -> void:
	if _planned_home or world == null:
		return
	_planned_home = true
	var ring: PackedVector3Array = world.ring_path
	if ring.size() < 24:
		return
	# 1 accidente parcial y 1 obra vial sobre tramos distintos del anillo inicial (lejos de comisaría y vías)
	var kinds := ["accident", "roadworks"]
	var picked := 0
	for step in range(4, ring.size() - 4, maxi(6, ring.size() / 6)):
		var pos := ring[step]
		if pos.distance_to(world.station_pos) < 55.0 or pos.distance_to(world.spawn_pos) < 50.0:
			continue
		if absf(pos.x) < 28.0 or absf(pos.z) < 28.0 or _near_rail(pos, 26.0):
			continue
		var nxt := ring[(step + 1) % ring.size()]
		var fwd := ((nxt - pos) * Vector3(1, 0, 1)).normalized()
		if fwd == Vector3.ZERO or _too_close(pos, 110.0):
			continue
		var k: String = kinds[picked % kinds.size()]
		_register_event(k, pos, fwd, {}, 1 if k == "accident" else 1, 5.2 if k == "accident" else 4.8)
		picked += 1
		if picked >= 2:
			break


func _plan_region(reg: Vector2i) -> void:
	if _planned_regions.has(reg) or world == null or world.chunks == null:
		return
	_planned_regions[reg] = true
	var roads := world.chunks.roads
	var gen := world.chunks.gen
	var sd := world.chunks.settlements
	if roads == null or gen == null:
		return
	var rrng := RandomNumberGenerator.new()
	rrng.seed = hash(reg) * 4099 + int(world.world_seed)
	var reg_rect := Rect2(Vector2(reg.x, reg.y) * SettlementDirector.REGION - Vector2.ONE * 700.0,
		Vector2.ONE * (SettlementDirector.REGION + 1400.0))

	# 1) Obras de edificio en solares urbanos (plan.gaps) dentro de esta región
	if sd != null:
		for cx in range(reg.x - 1, reg.x + 2):
			for cz in range(reg.y - 1, reg.y + 2):
				var d := sd.info(Vector2i(cx, cz))
				if float(d.radius) <= 0.0 or not reg_rect.has_point(Vector2(d.pos.x, d.pos.z)):
					continue
				var plan := ProceduralArchitectAI.layout(d)
				var gaps: Array = plan.get("gaps", [])
				if not gaps.is_empty():
					var gi := rrng.randi() % gaps.size()
					var gap: Dictionary = gaps[gi]
					var gmid := gap.mid as Vector2
					var gy := gen.height(gmid.x, gmid.y)
					if gy > gen.water_level(gmid.x, gmid.y) + 1.0:
						var gpos := Vector3(gmid.x, gy, gmid.y)
						if not _too_close(gpos, 180.0):
							var gfwd := (ProceduralArchitectAI.point(plan, gap, 1.0, 0.5) - ProceduralArchitectAI.point(plan, gap, 0.0, 0.5)).normalized()
							_register_event("building_site", gpos, Vector3(gfwd.x, 0.0, gfwd.y), {}, -1, 14.0, {"w": clampf(float(gap.w) * 0.68, 12.0, 26.0), "h": clampf(float(gap.h) * 0.68, 10.0, 20.0)})

	# 2) Finales de carretera / cul-de-sac -> carreteras sin terminar / calles cortadas señalizadas
	var closed_count := 0
	for r: Dictionary in roads.roundabouts:
		if String(r.type) != "culdesac" or not reg_rect.has_point(Vector2(r.pos.x, r.pos.z)):
			continue
		if closed_count >= 2 or rrng.randf() > 0.35:
			continue
		var r_arms: Array = r.arms
		if r_arms.is_empty():
			continue
		var in_dir: Vector3 = (r_arms[0] as Vector3).normalized()
		var at: Vector3 = (r.pos as Vector3) + in_dir * (RoadNetworkGenerator.outer_radius(r) + 14.0)
		at.y = gen.surface_height(at.x, at.z)
		if at.distance_to(world.spawn_pos) > 180.0 and not _too_close(at, 160.0):
			_register_event("unfinished_road", at, -in_dir, {}, 0, 0.0, {"width": float(r.get("road_w", 8.0))})
			closed_count += 1

	# 3) Accidentes y obras viales en carreteras y calles normales de la región
	var candidates: Array = []
	for road: Dictionary in roads.roads:
		if int(road.level) >= 5 or road.name == "Servicio" or road.name == "Enlace":
			continue
		if not reg_rect.intersects(road.rect):
			continue
		var pts: PackedVector3Array = road.pts
		if pts.size() < 16:
			continue
		var br: PackedByteArray = road.bridge
		var tn: PackedByteArray = road.tunnel
		var idx := clampi(int(pts.size() * rrng.randf_range(0.28, 0.72)), 5, pts.size() - 6)
		if br[idx] == 1 or tn[idx] == 1:
			continue
		var p := pts[idx]
		if maxf(absf(p.x), absf(p.z)) < 165.0 or _near_rail(p, 26.0):
			continue
		if not roads._rb_at_flat(p, 55.0).is_empty():
			continue
		candidates.append({"road": road, "idx": idx, "pos": p})
	if candidates.is_empty():
		return
	var target_count := mini(4, candidates.size())
	for n in target_count:
		var pick: Dictionary = candidates[rrng.randi() % candidates.size()]
		var p: Vector3 = pick.pos
		if _too_close(p, 210.0):
			continue
		var road: Dictionary = pick.road
		var pts: PackedVector3Array = road.pts
		var idx: int = pick.idx
		var fwd := ((pts[idx + 1] - pts[idx - 1]) * Vector3(1, 0, 1)).normalized()
		if fwd == Vector3.ZERO:
			continue
		var roll := rrng.randf()
		var kind := "accident" if roll < 0.45 else "roadworks"
		var lane := 0 if (kind == "roadworks" and int(road.level) >= 3 and rrng.randf() < 0.35) else 1
		var w_road: float = float(road.width)
		var lane_off := w_road * 0.25 if lane == 1 else 0.0
		var ep := p + fwd.cross(Vector3.UP) * lane_off
		ep.y = gen.surface_height(ep.x, ep.z)
		_register_event(kind, ep, fwd, road, lane, 0.0 if lane == 0 else 5.2, {"width": w_road})


func _too_close(p: Vector3, min_d: float) -> bool:
	var min_sq := min_d * min_d
	for e: Dictionary in events:
		if (e.pos as Vector3).distance_squared_to(p) < min_sq:
			return true
	return false


func _register_event(kind: String, pos: Vector3, fwd: Vector3, road: Dictionary, blocked_lane: int, speed_cap: float, extra: Dictionary = {}) -> void:
	if events.size() > 260:
		return
	var ev := {
		"id": _next_id,
		"kind": kind,
		"pos": pos,
		"fwd": fwd.normalized(),
		"right": fwd.cross(Vector3.UP).normalized(),
		"road": road,
		"blocked_lane": blocked_lane,
		"speed_cap": speed_cap,
		"length": 20.0 if kind == "roadworks" else (14.0 if kind == "accident" else 10.0),
		"half_w": float(extra.get("width", 10.0)) * 0.5,
		"extra": extra,
		"node": null,
	}
	_next_id += 1
	events.append(ev)


func _refresh_hazards() -> void:
	hazards.clear()
	if player == null:
		return
	var pp := player.global_position
	for e: Dictionary in events:
		if String(e.kind) == "building_site":
			continue
		if (e.pos as Vector3).distance_squared_to(pp) <= 360.0 * 360.0:
			hazards.append(e)


# ---------------------------------------------------------------- streaming y rendimiento (< 1.5 ms/frame)
func _process(delta: float) -> void:
	if world == null or player == null:
		return
	_poll_t += delta
	if _poll_t >= 0.28:
		_poll_t = 0.0
		if world.chunks != null and world.chunks.roads != null:
			var reg := SettlementDirector.cell_of(player.global_position.x, player.global_position.z)
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					_plan_region(reg + Vector2i(dx, dz))
		_refresh_hazards()
		_stream_step(false)
	_fx_t += delta
	if _fx_t >= 0.05:
		var dt := _fx_t
		_fx_t = 0.0
		_animate_nearby(dt)
	_interact_npcs()


func _interact_npcs() -> void:
	if stops == null or stops.contact_active or stops.menu_open or GameState.ui_open != 0:
		return
	var pl_officer := player as PlayerOfficer
	if pl_officer != null and pl_officer.vehicle != null:
		return
	var pp := player.global_position
	for i in range(_event_npcs.size() - 1, -1, -1):
		var n = _event_npcs[i]
		if n == null or not is_instance_valid(n):
			_event_npcs.remove_at(i)
			continue
		var np3 := n as Node3D
		if np3.global_position.distance_squared_to(pp) > 6.25:
			continue
		var person: Dictionary = np3.get_meta("person", {})
		if bool(np3.get_meta("injured", false)):
			if bool(np3.get_meta("treated", false)):
				continue
			GameState.set_prompt("[E] Asistir al herido del accidente")
			if Input.is_action_just_pressed("interact"):
				np3.set_meta("treated", true)
				GameState.say("Primeros auxilios aplicados a %s. Ambulancia 061 informada." % String(person.get("name", "la víctima")), UIKit.OK)
			return
		GameState.set_prompt("[E] Hablar / identificar a %s" % String(person.get("name", "implicado")))
		if Input.is_action_just_pressed("interact"):
			stops.open_ped_menu(person, np3, {"callout": "road_event"})
		return


func _stream_step(build_all_near: bool) -> void:
	var pp := player.global_position
	var act_sq := ACTIVATE_DIST * ACTIVATE_DIST
	var des_sq := DESPAWN_DIST * DESPAWN_DIST
	var built_this_tick := false
	for e: Dictionary in events:
		var d2 := (e.pos as Vector3).distance_squared_to(pp)
		if e.node != null and is_instance_valid(e.node):
			if d2 > des_sq:
				_teardown_event(e)
		elif d2 <= act_sq:
			if not build_all_near and built_this_tick:
				continue  # time-slicing: máximo 1 evento por tick
			_spawn_event(e)
			built_this_tick = true


func _animate_nearby(dt: float) -> void:
	var pp := player.global_position
	var t := Time.get_ticks_msec() * 0.001
	var blink := fmod(t * 2.8, 2.0) < 1.0
	for i in range(_rotors.size() - 1, -1, -1):
		var raw_r = _rotors[i]
		var n = raw_r.get("node")
		if is_instance_valid(n):
			(n as Node3D).rotate_y(float(raw_r.speed) * dt)
		else:
			_rotors.remove_at(i)
	for i in range(_beacons.size() - 1, -1, -1):
		var b = _beacons[i]
		if is_instance_valid(b):
			(b as Node3D).visible = blink
		else:
			_beacons.remove_at(i)
	for i in range(_smokes.size() - 1, -1, -1):
		var s = _smokes[i]
		if is_instance_valid(s):
			(s as CPUParticles3D).emitting = (s as Node3D).global_position.distance_squared_to(pp) < NEAR_FX_DIST * NEAR_FX_DIST
		else:
			_smokes.remove_at(i)


func _teardown_event(e: Dictionary) -> void:
	var n = e.get("node")
	e.node = null
	if n != null and is_instance_valid(n):
		(n as Node3D).queue_free()


func _spawn_event(e: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "RoadEvent_%d_%s" % [e.id, e.kind]
	var yaw := atan2(-(e.fwd as Vector3).x, -(e.fwd as Vector3).z)
	root.position = e.pos
	root.rotation.y = yaw
	world.add_child(root)
	e.node = root
	match String(e.kind):
		"accident":
			_build_accident(root, e)
		"roadworks":
			_build_roadworks(root, e)
		"unfinished_road":
			_build_unfinished(root, e)
		"building_site":
			_build_building_site(root, e)


# ---------------------------------------------------------------- ACCIDENTE YA OCURRIDO
func _build_accident(root: Node3D, e: Dictionary) -> void:
	var erng := RandomNumberGenerator.new()
	erng.seed = int(e.id) * 97 + int(world.world_seed)
	var car1 := _wreck_car(root, Vector3(0.0, 0.0, -1.2), deg_to_rad(erng.randf_range(12.0, 26.0)), deg_to_rad(4.5), erng)
	var car2 := _wreck_car(root, Vector3(-0.7, 0.0, 3.6), deg_to_rad(-erng.randf_range(18.0, 32.0)), deg_to_rad(-3.5), erng)
	car1.remove_from_group("traffic_cars")
	car2.remove_from_group("traffic_cars")
	# humo ligero de motor (solo se emite a < 95 m)
	var smoke := CPUParticles3D.new()
	smoke.amount = 14
	smoke.lifetime = 1.6
	smoke.position = Vector3(0.0, 1.15, -1.8)
	smoke.direction = Vector3(0.15, 1.0, 0.05)
	smoke.spread = 22.0
	smoke.gravity = Vector3(0.0, 1.2, 0.0)
	smoke.initial_velocity_min = 0.7
	smoke.initial_velocity_max = 1.8
	var sm_mesh := SphereMesh.new()
	sm_mesh.radius = 0.24
	sm_mesh.height = 0.42
	sm_mesh.radial_segments = 6
	sm_mesh.rings = 3
	sm_mesh.material = _mat("smoke", Color(0.22, 0.23, 0.25), 0.95, 0.0, 0.0, 0.52)
	smoke.mesh = sm_mesh
	smoke.emitting = false
	root.add_child(smoke)
	_smokes.append(smoke)

	# cristales en el suelo vía MultiMeshInstance3D (1 solo draw call)
	_scatter_glass(root, erng)

	# conos y baliza V-16 ámbar
	for cz in [-9.0, -6.2, 6.2, 8.8]:
		var cone := UIKitCone.make()
		cone.position = Vector3(-1.8 if absf(cz) > 7.0 else -2.1, 0.0, cz)
		root.add_child(cone)
	_beacon(root, Vector3(0.0, 1.48, -1.2))
	_beacon(root, Vector3(-1.8, 0.08, -7.8))

	# herido en arcén + conductor atendiendo el golpe
	var inj := _spawn_event_npc(root, Vector3(2.3, 0.14, 0.8), GameState.make_person({"sex": "M" if erng.randf() < 0.5 else "F"}), false)
	inj.rotation_degrees = Vector3(-86, 15, 0)
	inj.set_meta("injured", true)
	var drv := _spawn_event_npc(root, Vector3(2.0, 0.0, -3.5), GameState.make_person(), false)
	drv.rotation.y = PI * 0.2


func _wreck_car(root: Node3D, pos: Vector3, yaw: float, roll: float, rng: RandomNumberGenerator) -> TrafficCar:
	var car := TrafficCar.new()
	var col: Color = GameState.pick(GameState.CAR_COLORS)[1]
	car.build(col)
	root.add_child(car)
	car.position = pos
	car.rotation = Vector3(deg_to_rad(3.5), yaw, roll)
	car.state = TrafficCar.State.WRECK
	car.has_driver = false
	var hit_world := car.global_transform * Vector3(rng.randf_range(-0.4, 0.4), 0.75, -2.0)
	car.apply_wreck_damage(hit_world, car.global_transform.basis.z, rng.randf_range(12.5, 19.0))
	return car


func _scatter_glass(root: Node3D, rng: RandomNumberGenerator) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 36
	mm.mesh = _box_mesh("glass_shard", Vector3(0.11, 0.014, 0.09))
	for i in 36:
		var ang := rng.randf() * TAU
		var d := rng.randf_range(0.6, 4.2)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rng.randf_range(0.6, 1.4), 1.0, rng.randf_range(0.6, 1.4)))
		mm.set_instance_transform(i, Transform3D(b, Vector3(cos(ang) * d, 0.055, sin(ang) * d + 1.0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat("glass_debris", Color(0.72, 0.88, 0.96), 0.08, 0.2, 0.12, 0.72)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)


func _beacon(root: Node3D, pos: Vector3) -> void:
	var base := MeshInstance3D.new()
	base.mesh = _cyl_mesh("v16_base", 0.09, 0.05, 8)
	base.position = pos
	base.material_override = _mat("dark_plastic", Color("#1b1d20"), 0.85)
	root.add_child(base)
	var bulb := MeshInstance3D.new()
	bulb.mesh = _cyl_mesh("v16_bulb", 0.075, 0.09, 8)
	bulb.position = pos + Vector3(0, 0.06, 0)
	bulb.material_override = _mat("v16_amber", Color("#ff9800"), 0.2, 0.0, 4.8)
	root.add_child(bulb)
	_beacons.append(bulb)


# ---------------------------------------------------------------- OBRAS VIALES Y CALLES CORTADAS
func _build_roadworks(root: Node3D, e: Dictionary) -> void:
	var total_block: bool = int(e.blocked_lane) == 0
	var hw := clampf(float(e.half_w), 3.6, 7.0)
	var erng := RandomNumberGenerator.new()
	erng.seed = int(e.id) * 131 + int(world.world_seed)
	# zanja / tramo fresado central
	var pit_w := hw * (1.3 if total_block else 0.68)
	_solid_box(root, Vector3(pit_w, 0.05, 7.5), Vector3(0.0, 0.035, 0.0), _mat("trench_mud", Color("#5c4833"), 0.96), false)
	_solid_box(root, Vector3(pit_w + 0.5, 0.14, 0.6), Vector3(0.0, 0.08, -3.9), _mat("trench_rim", Color("#735b41"), 0.95), false)
	_solid_box(root, Vector3(pit_w + 0.5, 0.14, 0.6), Vector3(0.0, 0.08, 3.9), _mat("trench_rim", Color("#735b41"), 0.95), false)
	# vallas amarillas/rojas + conos
	if total_block:
		for sz in [-8.2, 8.2]:
			var n := int(maxf(2.0, hw * 2.0 / 2.2))
			for k in n:
				var bx := lerpf(-hw + 1.0, hw - 1.0, float(k) / maxf(1.0, float(n - 1)))
				_fence_panel(root, Vector3(bx, 0.0, sz), 0.0)
			_sign_board(root, Vector3(0.0, 0.0, sz + (1.2 if sz > 0 else -1.2)), "CALLE CORTADA\nDESVÍO" if sz > 0 else "OBRAS\nDESVÍO", Color("#f2b705"), 0.0 if sz > 0 else PI)
	else:
		for k in 5:
			var fz := -7.5 + k * 3.75
			_fence_panel(root, Vector3(-1.9, 0.0, fz), PI * 0.5)
		for side_z in [-9.8, 9.8]:
			_fence_panel(root, Vector3(0.0, 0.0, side_z), 0.0)
			_sign_board(root, Vector3(-1.8, 0.0, side_z + (1.3 if side_z > 0 else -1.3)), "OBRAS\nESTRECHAMIENTO", Color("#f2b705"), 0.0 if side_z > 0 else PI)
	for cz in [-11.5, -9.2, 9.2, 11.5]:
		var cone := UIKitCone.make()
		cone.position = Vector3(-2.1 if not total_block else -hw * 0.45, 0.0, cz)
		root.add_child(cone)
		_beacon(root, Vector3(cone.position.x, 0.72, cz))
	# maquinaria de obra (excavadora o apisonadora)
	if erng.randf() < 0.55:
		_excavator(root, Vector3(0.0, 0.0, -5.2))
	else:
		_roller(root, Vector3(0.0, 0.0, -5.2))
	# operarios con chaleco reflectante y casco amarillo
	var w1 := _spawn_event_npc(root, Vector3(pit_w * 0.5 + 0.7, 0.0, 2.2), GameState.make_person({"sex": "M"}), true)
	w1.rotation.y = -PI * 0.4
	if total_block:
		var w2 := _spawn_event_npc(root, Vector3(-1.4, 0.0, 6.2), GameState.make_person({"sex": "M"}), true)
		w2.rotation.y = PI * 0.1


# ---------------------------------------------------------------- CARRETERA SIN TERMINAR
func _build_unfinished(root: Node3D, e: Dictionary) -> void:
	var hw := clampf(float(e.half_w), 3.4, 6.5)
	_solid_box(root, Vector3(hw * 2.0, 0.045, 16.0), Vector3(0.0, 0.042, -8.5), _mat("gravel_road", Color("#6c6862"), 0.96), false)
	var count := maxi(3, int(hw * 2.0 / 2.2))
	for i in count:
		var bx := lerpf(-hw + 1.0, hw - 1.0, float(i) / maxf(1.0, float(count - 1)))
		_new_jersey(root, Vector3(bx, 0.0, 0.4), i % 2 == 0)
		var cone := UIKitCone.make()
		cone.position = Vector3(bx, 0.0, 2.2)
		root.add_child(cone)
	_sign_board(root, Vector3(0.0, 0.0, 2.7), "TRAMO EN\nCONSTRUCCIÓN", Color("#f2b705"), 0.0)
	_beacon(root, Vector3(-hw + 1.0, 0.88, 0.4))
	_beacon(root, Vector3(hw - 1.0, 0.88, 0.4))


# ---------------------------------------------------------------- EDIFICIO EN OBRA (GRÚA Y ANDAMIOS)
func _build_building_site(root: Node3D, e: Dictionary) -> void:
	var ex: Dictionary = e.extra
	var w: float = float(ex.get("w", 16.0))
	var h: float = float(ex.get("h", 14.0))
	var concrete := _mat("work_concrete", Color("#8d8b85"), 0.92)
	var steel := _mat("scaffold_steel", Color("#707780"), 0.45, 0.75)
	var mesh_net := _mat("work_net", Color("#2a7d43"), 0.88, 0.0, 0.0, 0.62)
	var crane_yel := _mat("crane_yellow", Color("#e09c19"), 0.42, 0.25)
	# solera de obra + 3 plantas de pilares y forjados
	_solid_box(root, Vector3(w, 0.25, h), Vector3(0.0, 0.12, 0.0), concrete, true)
	var floors := 3
	var fh := 3.2
	for f in floors:
		var fy := (f + 1) * fh
		for px in [-w * 0.42, 0.0, w * 0.42]:
			for pz in [-h * 0.42, 0.0, h * 0.42]:
				_solid_box(root, Vector3(0.45, fh, 0.45), Vector3(px, fy - fh * 0.5, pz), concrete, false)
		if f < floors - 1:
			_solid_box(root, Vector3(w * 0.92, 0.26, h * 0.92), Vector3(0.0, fy, 0.0), concrete, true)
	# malla de obra envolvente en planta alta
	for sx in [-1.0, 1.0]:
		_solid_box(root, Vector3(0.06, fh, h * 0.94), Vector3(sx * w * 0.48, fh * 1.5, 0.0), mesh_net, false)
	for sz in [-1.0, 1.0]:
		_solid_box(root, Vector3(w * 0.94, fh, 0.06), Vector3(0.0, fh * 1.5, sz * h * 0.48), mesh_net, false)
	# andamios tubulares en MultiMeshInstance3D (1 solo draw call)
	var posts := 24
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = posts * 2
	mm.mesh = _cyl_mesh("scaff_tube", 0.05, floors * fh, 6)
	var idx := 0
	for k in posts:
		var a := TAU * float(k) / float(posts)
		var px := clampf(cos(a) * w * 0.54, -w * 0.52, w * 0.52)
		var pz := clampf(sin(a) * h * 0.54, -h * 0.52, h * 0.52)
		mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(px, floors * fh * 0.5, pz)))
		idx += 1
		mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY.rotated(Vector3.RIGHT, PI * 0.5).scaled(Vector3(1.0, 0.35, 1.0)), Vector3(px, fh, pz)))
		idx += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = steel
	root.add_child(mmi)
	# valla perimetral de obra en frente
	for k in 5:
		var bx := lerpf(-w * 0.44, w * 0.44, float(k) / 4.0)
		_fence_panel(root, Vector3(bx, 0.0, h * 0.58), 0.0)
	# grúa torre con pluma giratoria lenta
	var mast_h := 22.0
	_solid_box(root, Vector3(1.2, mast_h, 1.2), Vector3(-w * 0.25, mast_h * 0.5, 0.0), crane_yel, true)
	var jib_piv := Node3D.new()
	jib_piv.position = Vector3(-w * 0.25, mast_h, 0.0)
	root.add_child(jib_piv)
	_solid_box(jib_piv, Vector3(1.4, 1.6, 1.8), Vector3(0.0, 0.8, 0.0), crane_yel, false)
	_solid_box(jib_piv, Vector3(1.1, 0.85, 22.0), Vector3(0.0, 0.9, -4.5), crane_yel, false)
	_solid_box(jib_piv, Vector3(1.4, 1.6, 2.2), Vector3(0.0, 0.7, 5.5), concrete, false)
	_solid_box(jib_piv, Vector3(0.08, 7.0, 0.08), Vector3(0.0, -2.5, -12.0), steel, false)
	_rotors.append({"node": jib_piv, "speed": 0.07})
	var worker := _spawn_event_npc(root, Vector3(0.0, 0.25, h * 0.52), GameState.make_person({"sex": "M"}), true)
	worker.rotation.y = 0.0


# ---------------------------------------------------------------- piezas modulares
func _solid_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, collide: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _box_mesh("%s_%.2f_%.2f_%.2f" % [mat.resource_name, size.x, size.y, size.z], size)
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = pos
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		parent.add_child(sb)
	return mi


func _fence_panel(root: Node3D, pos: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	root.add_child(n)
	var steel := _mat("steel_leg", Color("#3a3e44"), 0.5, 0.7)
	var body := _mat("fence_yel", Color("#f2b705"), 0.5)
	var stripe := _mat("fence_red", Color("#d62828"), 0.5)
	_solid_box(n, Vector3(0.08, 0.95, 0.08), Vector3(-0.9, 0.48, 0.0), steel, false)
	_solid_box(n, Vector3(0.08, 0.95, 0.08), Vector3(0.9, 0.48, 0.0), steel, false)
	_solid_box(n, Vector3(1.9, 0.55, 0.07), Vector3(0.0, 0.65, 0.0), body, true)
	_solid_box(n, Vector3(1.85, 0.16, 0.08), Vector3(0.0, 0.72, 0.0), stripe, false)


func _new_jersey(root: Node3D, pos: Vector3, red: bool) -> void:
	var n := Node3D.new()
	n.position = pos
	root.add_child(n)
	var mat := _mat("nj_red" if red else "nj_wht", Color("#d62828") if red else Color("#ecece6"), 0.78)
	_solid_box(n, Vector3(2.0, 0.45, 0.65), Vector3(0.0, 0.225, 0.0), mat, true)
	_solid_box(n, Vector3(1.98, 0.42, 0.36), Vector3(0.0, 0.64, 0.0), mat, false)


func _sign_board(root: Node3D, pos: Vector3, txt: String, col: Color, yaw: float) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	root.add_child(n)
	_solid_box(n, Vector3(0.08, 1.8, 0.08), Vector3(0.0, 0.9, 0.0), _mat("steel_leg", Color("#3a3e44"), 0.5, 0.7), false)
	_solid_box(n, Vector3(1.55, 0.75, 0.06), Vector3(0.0, 1.55, 0.0), _mat("sign_bg", col, 0.5), false)
	var l := Label3D.new()
	l.text = txt
	l.font_size = 56
	l.pixel_size = 0.0028
	l.modulate = Color("#111111")
	l.outline_size = 0
	l.position = Vector3(0.0, 1.55, 0.04)
	n.add_child(l)


func _excavator(root: Node3D, pos: Vector3) -> void:
	var n := Node3D.new()
	n.position = pos
	root.add_child(n)
	var yel := _mat("mach_yel", Color("#e5a319"), 0.45, 0.2)
	var dark := _mat("mach_dark", Color("#1b1d20"), 0.85, 0.3)
	var glass := _mat("mach_glass", Color(0.25, 0.38, 0.46), 0.1, 0.2, 0.0, 0.55)
	for sx in [-0.9, 0.9]:
		_solid_box(n, Vector3(0.45, 0.55, 3.2), Vector3(sx, 0.28, 0.0), dark, true)
	_solid_box(n, Vector3(1.9, 0.85, 2.5), Vector3(0.0, 1.0, 0.2), yel, true)
	_solid_box(n, Vector3(1.05, 1.15, 1.35), Vector3(-0.35, 1.95, 0.1), glass, false)
	var boom := Node3D.new()
	boom.position = Vector3(0.35, 1.5, -0.7)
	boom.rotation.x = deg_to_rad(32.0)
	n.add_child(boom)
	_solid_box(boom, Vector3(0.34, 0.42, 2.7), Vector3(0.0, 0.0, -1.35), yel, false)
	var stick := Node3D.new()
	stick.position = Vector3(0.0, 0.0, -2.55)
	stick.rotation.x = deg_to_rad(-72.0)
	boom.add_child(stick)
	_solid_box(stick, Vector3(0.26, 0.3, 2.0), Vector3(0.0, 0.0, -1.0), yel, false)
	_solid_box(stick, Vector3(0.85, 0.55, 0.72), Vector3(0.0, -0.15, -2.05), dark, false)
	_beacon(n, Vector3(-0.35, 2.56, 0.1))


func _roller(root: Node3D, pos: Vector3) -> void:
	var n := Node3D.new()
	n.position = pos
	root.add_child(n)
	var yel := _mat("mach_yel", Color("#e5a319"), 0.45, 0.2)
	var iron := _mat("roller_steel", Color("#6a7078"), 0.35, 0.85)
	var dark := _mat("mach_dark", Color("#1b1d20"), 0.85, 0.3)
	var drum := MeshInstance3D.new()
	drum.mesh = _cyl_mesh("roller_drum", 0.56, 1.75, 14)
	drum.rotation.z = PI * 0.5
	drum.position = Vector3(0.0, 0.56, -1.25)
	drum.material_override = iron
	n.add_child(drum)
	_solid_box(n, Vector3(1.5, 0.9, 2.1), Vector3(0.0, 1.05, 0.75), yel, true)
	_solid_box(n, Vector3(1.3, 0.15, 1.3), Vector3(0.0, 2.35, 0.7), yel, false)
	for sx in [-0.68, 0.68]:
		_solid_box(n, Vector3(0.28, 0.9, 0.9), Vector3(sx, 0.45, 1.2), dark, false)
	_beacon(n, Vector3(0.0, 2.45, 0.7))


func _spawn_event_npc(root: Node3D, pos: Vector3, person: Dictionary, worker: bool) -> CharacterModel:
	var npc := CharacterModel.npc(person)
	if worker:
		var sk := npc.skeleton
		if sk != null:
			var hi_vis := _mat("worker_vest_mat", Color("#d9ea00"), 0.55, 0.0, 0.14)
			var stripe_m := _mat("worker_stripe_mat", Color("#dde4ec"), 0.25, 0.6, 0.12)
			var helm := _mat("worker_helmet_mat", Color("#f5c400"), 0.35, 0.1)
			var chest_att := BoneAttachment3D.new()
			chest_att.bone_name = "Spine2"
			sk.add_child(chest_att)
			_solid_box(chest_att, Vector3(0.41, 0.42, 0.26), Vector3(0.0, 0.04, 0.0), hi_vis, false)
			_solid_box(chest_att, Vector3(0.42, 0.05, 0.27), Vector3(0.0, -0.06, 0.0), stripe_m, false)
			_solid_box(chest_att, Vector3(0.42, 0.05, 0.27), Vector3(0.0, 0.08, 0.0), stripe_m, false)
			var head_att := BoneAttachment3D.new()
			head_att.bone_name = "Head"
			sk.add_child(head_att)
			var cap := MeshInstance3D.new()
			cap.mesh = _cyl_mesh("hardhat", 0.135, 0.11, 10)
			cap.position = Vector3(0.0, 0.16, 0.01)
			cap.material_override = helm
			head_att.add_child(cap)
			_solid_box(head_att, Vector3(0.22, 0.025, 0.09), Vector3(0.0, 0.11, -0.14), helm, false)
	npc.add_to_group("npcs")
	npc.set_meta("person", person)
	npc.position = pos
	root.add_child(npc)
	_event_npcs.append(npc)
	if npc.anim != null and npc.anim.has_animation("Idle"):
		npc.anim.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
		npc.anim.play("Idle")
	return npc
