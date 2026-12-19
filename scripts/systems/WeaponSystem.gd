class_name WeaponSystem
extends Node
## Armamento reglamentario del agente: pistola HK USP, táser X26, defensa extensible, subfusil MP5 y
## escopeta de corredera. Se desenfundan con 1-5, se enfundan con H y se apunta manteniendo el botón derecho.
## La emisora (radio) se acopla a la mano izquierda cuando se usa el MDT / la radio.

const MODEL_DIR := "res://assets/models/weapons/"
## Balística ligera: cargador, cadencia (s), alcance (m), dispersión, retroceso y proyectiles.
const STATS := {
	"pistol": {"mag": 13, "reserve": 39, "rate": 0.18, "range": 80.0, "spread": 0.012, "kick": 0.028, "pellets": 1, "auto": false},
	"taser": {"mag": 2, "reserve": 4, "rate": 1.2, "range": 7.5, "spread": 0.01, "kick": 0.006, "pellets": 1, "auto": false},
	"smg": {"mag": 30, "reserve": 90, "rate": 0.08, "range": 120.0, "spread": 0.02, "kick": 0.012, "pellets": 1, "auto": true},
	"shotgun": {"mag": 6, "reserve": 24, "rate": 0.85, "range": 40.0, "spread": 0.07, "kick": 0.07, "pellets": 8, "auto": false},
	"baton": {"mag": 0, "reserve": 0, "rate": 0.6, "range": 1.9, "spread": 0.0, "kick": 0.0, "pellets": 1, "auto": false},
}
const IMPACTS := 24
const WEAPONS := [
	{"key": "weapon_1", "id": "pistol", "off": Vector3(0.0, 0.035, -0.05), "name": "Pistola HK USP 9 mm", "file": "Pistol_HK_USP.glb", "ready": "Ready_Low", "aim": "Aim_Pistol", "grip": Vector3(0.0, 0.07, 0.0), "roll": 0.0, "kind": "firearm"},
	{"key": "weapon_2", "id": "taser", "off": Vector3(0.0, 0.032, -0.046), "name": "Táser X26", "file": "Taser_X26.glb", "ready": "Ready_Low", "aim": "Aim_Pistol", "grip": Vector3(0.0, 0.07, 0.0), "roll": 0.0, "kind": "taser"},
	{"key": "weapon_3", "id": "baton", "off": Vector3(0.0, 0.0, -0.03), "name": "Defensa extensible", "file": "Baton_Extensible.glb", "ready": "Baton_Ready", "aim": "Baton_Ready", "grip": Vector3(0.0, 0.06, 0.0), "roll": 0.0, "kind": "baton"},
	{"key": "weapon_4", "id": "smg", "off": Vector3(0.0, 0.03, -0.044), "name": "Subfusil HK MP5", "file": "SMG_HK_MP5.glb", "ready": "Ready_Low", "aim": "Aim_Long", "grip": Vector3(0.0, 0.07, 0.0), "roll": 0.0, "kind": "firearm"},
	{"key": "weapon_5", "id": "shotgun", "off": Vector3(0.0, 0.026, -0.072), "name": "Escopeta de corredera cal. 12", "file": "Shotgun_Pump_12.glb", "ready": "Ready_Low", "aim": "Aim_Long", "grip": Vector3(0.0, 0.07, 0.0), "roll": 0.0, "kind": "firearm"},
]

var player: PlayerOfficer
var current := -1
var aiming := false
var _skeleton: Skeleton3D
var _attach_r: BoneAttachment3D
var _attach_l: BoneAttachment3D
var _nodes := {}
var _radio: Node3D
var ammo := {}              # id -> [en el cargador, de reserva]
var shots_fired := 0
var _cool := 0.0
var _trigger := false
var _reload_t := 0.0
var _impacts: Array = []
var _next_impact := 0
var _flash: OmniLight3D
var _audio: AudioStreamPlayer
var _hud: Label
var _dot: ColorRect


func _ready() -> void:
	player = get_parent() as PlayerOfficer
	call_deferred("_setup")


## Vuelve a enganchar las armas cuando cambia el modelo del agente.
func rebind() -> void:
	holster(true)
	_nodes = {}
	_radio = null
	_setup()


func _build_extras() -> void:
	if _flash != null:
		return
	for id in STATS:
		ammo[id] = [STATS[id].mag, STATS[id].reserve]
	var hole := StandardMaterial3D.new()
	hole.albedo_color = Color(0.05, 0.05, 0.05)
	hole.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var disc := SphereMesh.new()
	disc.radius = 0.025
	disc.height = 0.02
	disc.material = hole
	var chip := BoxMesh.new()
	chip.size = Vector3.ONE * 0.015
	var chip_mat := StandardMaterial3D.new()
	chip_mat.albedo_color = Color(0.75, 0.7, 0.62)
	chip.material = chip_mat
	for i in IMPACTS:  # reserva fija de impactos: se reutilizan en círculo
		var mark := MeshInstance3D.new()
		mark.mesh = disc
		mark.top_level = true
		mark.visible = false
		var dust := CPUParticles3D.new()
		dust.one_shot = true
		dust.emitting = false
		dust.amount = 10
		dust.lifetime = 0.45
		dust.explosiveness = 1.0
		dust.spread = 50.0
		dust.initial_velocity_min = 0.8
		dust.initial_velocity_max = 2.4
		dust.mesh = chip
		mark.add_child(dust)
		add_child(mark)
		_impacts.append(mark)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.75, 0.4)
	_flash.omni_range = 6.0
	_flash.light_energy = 0.0
	_flash.top_level = true
	add_child(_flash)
	_audio = AudioStreamPlayer.new()
	_audio.stream = _shot_stream()
	_audio.max_polyphony = 4
	add_child(_audio)
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Label.new()
	_hud.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hud.position = Vector2(-330, -190)
	_hud.size = Vector2(310, 30)
	_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_theme_font_size_override("font_size", 22)
	_hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(_hud)
	_dot = ColorRect.new()
	_dot.set_anchors_preset(Control.PRESET_CENTER)
	_dot.position = Vector2(-2, -2)
	_dot.size = Vector2(4, 4)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_dot)


static func _shot_stream() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate / 4 * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var low := 0.0
	for i in rate / 4:
		low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.45)
		data.encode_s16(i * 2, int(low * exp(-float(i) / (rate * 0.035)) * 22000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


func _npc_manager() -> NPCManager:
	return get_tree().get_first_node_in_group("npc_manager") as NPCManager


## Peatón (o implicado en un aviso) que cruza la línea de tiro, y a qué distancia.
func _npc_on_ray(from: Vector3, to: Vector3) -> Dictionary:
	var best := {}
	var bd := from.distance_to(to)
	for n: Node3D in get_tree().get_nodes_in_group("npcs"):
		if not is_instance_valid(n) or not n.is_visible_in_tree() or absf(n.global_position.x - from.x) > 130.0 or absf(n.global_position.z - from.z) > 130.0:
			continue
		var pair := Geometry3D.get_closest_points_between_segments(from, to, n.global_position + Vector3(0, 0.2, 0), n.global_position + Vector3(0, 1.65, 0))
		if pair[0].distance_to(pair[1]) < 0.32 and from.distance_to(pair[0]) < bd:
			bd = from.distance_to(pair[0])
			best = {"node": n, "at": pair[0]}
	return best


func _impact(at: Vector3, normal: Vector3, mark: bool) -> void:
	var m: MeshInstance3D = _impacts[_next_impact]
	_next_impact = (_next_impact + 1) % IMPACTS
	m.global_position = at + normal * 0.004
	m.visible = mark
	var dust := m.get_child(0) as CPUParticles3D
	dust.direction = normal
	dust.restart()
	dust.emitting = true


func _hit_person(n: Node3D, id: String) -> void:
	var peds := _npc_manager()
	var person: Dictionary = n.get_meta("person", {})
	var threat := String(person.get("trait", "")) == "agresivo" or String(person.get("requisitoria", "")) != ""
	if peds != null and peds.pool.has(n):
		if id == "baton":
			peds.command(n, "surrender", null)
			n.set_meta("calm", 10.0)
		else:
			peds.knock_down(n)
	else:
		var ap := n.find_children("*", "AnimationPlayer", true, false)
		if ap.size() > 0:
			(ap[0] as AnimationPlayer).play("Hands_Up", 0.15)
	if id in ["pistol", "smg", "shotgun"]:
		GameState.add_score(-300)
		GameState.say("Uso de arma de fuego contra una persona. Intervención bajo investigación (-300).", UIKit.BAD)
	elif threat:
		GameState.add_score(50)
		GameState.say("Sujeto reducido con medios no letales (+50).", UIKit.OK)
	else:
		GameState.add_score(-60)
		GameState.say("Uso de la fuerza no justificado sobre un ciudadano (-60).", UIKit.BAD)


## Un disparo (o golpe) desde el centro de la cámara. `aim_at` permite probarlo sin ratón.
func fire(aim_at: Variant = null) -> bool:
	if current < 0 or _cool > 0.0 or _reload_t > 0.0 or player.vehicle != null or player.busy:
		return false
	var id: String = WEAPONS[current].id
	var s: Dictionary = STATS[id]
	if int(s.mag) > 0:
		if int(ammo[id][0]) <= 0:
			GameState.say("Sin munición en el cargador. [R] recargar.", UIKit.WARN)
			_cool = 0.6
			return false
		ammo[id][0] -= 1
	_cool = float(s.rate)
	shots_fired += 1
	var cam := player.cam
	var from := cam.global_position
	var forward := -cam.global_transform.basis.z if aim_at == null else (aim_at as Vector3 - from).normalized()
	# en tercera persona la cámara va detrás: el tiro empieza a la altura del agente
	var skip := maxf(0.0, (player.global_position + Vector3(0, 1.5, 0) - from).dot(forward))
	from += forward * skip
	var space := player.get_world_3d().direct_space_state
	var struck := {}
	for p in int(s.pellets):
		var spread := float(s.spread) * (0.45 if aiming else 1.0)
		var dir := (forward + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var to := from + dir * float(s.range)
		var q := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, [player.get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			to = hit.position
		var who := _npc_on_ray(from, to)
		if not who.is_empty():
			struck[who.node] = true
			_impact(who.at, -dir, false)
		elif not hit.is_empty() and id != "baton":
			_impact(hit.position, hit.normal, id != "taser")
	for n in struck:
		_hit_person(n, id)
	if int(s.mag) > 0:
		player.pitch = clampf(player.pitch + float(s.kick), -1.2, 1.2)
		player.yaw += randf_range(-0.35, 0.35) * float(s.kick)
	if id in ["pistol", "smg", "shotgun"]:
		_flash.global_position = player.global_position + Vector3(0, 1.4, 0) + forward * 0.7
		_flash.light_energy = 3.0
		_audio.pitch_scale = 0.6 if id == "shotgun" else (1.15 if id == "smg" else 1.0)
		_audio.play()
		var peds := _npc_manager()
		if peds != null:
			peds.panic(player.global_position, 35.0)
	return true


func reload() -> void:
	if current < 0 or _reload_t > 0.0 or player.crouching:
		return
	var id: String = WEAPONS[current].id
	if int(STATS[id].mag) == 0 or int(ammo[id][0]) >= int(STATS[id].mag) or int(ammo[id][1]) <= 0:
		return
	var long_gun := String(WEAPONS[current].aim) == "Aim_Long"
	if player.play_action("Reload_Long" if long_gun else "Reload_Pistol"):
		_reload_t = 2.0 if long_gun else 1.5
		GameState.say("Recargando...", UIKit.MUTED)


func _setup() -> void:
	_build_extras()
	var sk := player.model.find_children("*", "Skeleton3D", true, false)
	if sk.size() == 0:
		return
	_skeleton = sk[0] as Skeleton3D
	_attach_r = BoneAttachment3D.new()
	_attach_r.name = "Attach_HandR"
	_attach_r.bone_name = "HA_R"
	_skeleton.add_child(_attach_r)
	_attach_l = BoneAttachment3D.new()
	_attach_l.name = "Attach_HandL"
	_attach_l.bone_name = "HA_L"
	_skeleton.add_child(_attach_l)
	for i in WEAPONS.size():
		var w: Dictionary = WEAPONS[i]
		var holder := Node3D.new()
		holder.name = "Grip_" + String(w.id)
		holder.rotation = Vector3(deg_to_rad(90.0), 0.0, deg_to_rad(float(w.roll)))
		holder.position = w.grip
		holder.visible = false
		var m := (load(MODEL_DIR + String(w.file)) as PackedScene).instantiate() as Node3D
		m.position = w.off  # la empunadura queda dentro del puno
		holder.add_child(m)
		_attach_r.add_child(holder)
		_nodes[i] = holder
	var rh := Node3D.new()
	rh.name = "Grip_radio"
	rh.rotation = Vector3(deg_to_rad(90.0), 0.0, deg_to_rad(90.0))
	rh.position = Vector3(0.0, 0.05, 0.0)
	var rm := (load(MODEL_DIR + "Radio_Motorola.glb") as PackedScene).instantiate() as Node3D
	rh.add_child(rm)
	rh.visible = false
	_attach_l.add_child(rh)
	_radio = rh


func current_weapon() -> Dictionary:
	return WEAPONS[current] if current >= 0 else {}


func is_armed() -> bool:
	return current >= 0


func holster(silent := false) -> void:
	if current < 0:
		return
	(_nodes[current] as Node3D).visible = false
	current = -1
	aiming = false
	_trigger = false
	_reload_t = 0.0
	player.idle_anim = "Idle"
	player.aim_anim = ""
	if not silent:
		GameState.say("Arma enfundada.", UIKit.MUTED)


func draw(i: int) -> void:
	if _skeleton == null or i < 0 or i >= WEAPONS.size():
		return
	if player.vehicle != null or player.busy:
		return
	if current == i:
		holster()
		return
	if current >= 0:
		(_nodes[current] as Node3D).visible = false
	current = i
	_reload_t = 0.0
	var w: Dictionary = WEAPONS[i]
	(_nodes[i] as Node3D).visible = true
	player.idle_anim = String(w.ready)
	player.aim_anim = String(w.aim)
	player._cur_anim = ""
	GameState.say("%s desenfundada. [Botón derecho] apuntar · [H] enfundar" % w.name, UIKit.WARN)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.ui_open != 0:
		return
	for i in WEAPONS.size():
		if event.is_action_pressed(WEAPONS[i].key):
			draw(i)
			return
	if event.is_action_pressed("weapon_holster"):
		holster()
	if event.is_action_pressed("reload"):
		reload()
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_trigger = (event as InputEventMouseButton).pressed and current >= 0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if _trigger:
			fire()
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		aiming = (event as InputEventMouseButton).pressed and current >= 0


func _process(delta: float) -> void:
	if player == null or _flash == null:
		return
	_cool = maxf(0.0, _cool - delta)
	_flash.light_energy = move_toward(_flash.light_energy, 0.0, delta * 40.0)
	if _reload_t > 0.0:
		_reload_t -= delta
		if _reload_t <= 0.0 and current >= 0:
			var rid: String = WEAPONS[current].id
			var n: int = mini(int(STATS[rid].mag) - int(ammo[rid][0]), int(ammo[rid][1]))
			ammo[rid][0] += n
			ammo[rid][1] -= n
	if _trigger and current >= 0 and STATS[WEAPONS[current].id].auto:
		fire()
	_dot.visible = current >= 0 and player.vehicle == null
	_hud.visible = current >= 0 and int(STATS[WEAPONS[current].id].mag) > 0
	if _hud.visible:
		var a: Array = ammo[WEAPONS[current].id]
		_hud.text = "%d / %d" % [a[0], a[1]]
	# encañonar a alguien cercano hace que levante las manos
	if aiming and current >= 0:
		var cam := player.cam
		var who := _npc_on_ray(cam.global_position, cam.global_position - cam.global_transform.basis.z * 14.0)
		if not who.is_empty():
			var peds := _npc_manager()
			if peds != null and peds.pool.has(who.node) and who.node.get_meta("state") != "surrender":
				peds.command(who.node, "surrender", null)
				who.node.set_meta("calm", 6.0)
	if player.vehicle != null and current >= 0:
		holster(true)
	if _radio != null:
		_radio.visible = player._cur_anim == "Use_Tablet_Radio"
	player.aiming = aiming and current >= 0
