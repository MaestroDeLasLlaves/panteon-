extends Node3D
## Zona de efecto magico 3D temporal en el mapa (fuego, curacion, veneno, hielo) con tick real.

var effect_type: String = "fuego"
var radius: float = 3.5
var duration: float = 12.0
var intensity: int = 8

var _tick_timer: float = 0.0
var _pulse: float = 0.0
var _ring_mesh: MeshInstance3D
var _ring_mat: StandardMaterial3D


func _ready() -> void:
	var world_rad := clampf(radius / 32.0 if radius > 12.0 else radius, 1.5, 8.5)
	radius = world_rad

	var col := Color("#ff595e")
	match effect_type:
		"curacion":
			col = Color("#8ac926")
		"veneno":
			col = Color("#9b5de5")
		"hielo":
			col = Color("#00bbf9")

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.30)

	var disc := CylinderMesh.new()
	disc.top_radius = world_rad
	disc.bottom_radius = world_rad
	disc.height = 0.05
	disc.radial_segments = 24
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.mesh = disc
	_ring_mesh.material_override = _ring_mat
	_ring_mesh.position = Vector3(0, 0.05, 0)
	add_child(_ring_mesh)

	var lbl := Label3D.new()
	lbl.text = effect_type.to_upper()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24
	lbl.pixel_size = 0.009
	lbl.modulate = col
	lbl.outline_size = 6
	lbl.position = Vector3(0, 0.9, 0)
	add_child(lbl)


func _process(delta: float) -> void:
	duration -= delta
	_pulse += delta * 5.0
	if duration <= 0.0:
		queue_free()
		return

	if _ring_mat:
		_ring_mat.albedo_color.a = clampf(0.24 + sin(_pulse) * 0.08, 0.12, 0.42)

	_tick_timer += delta
	if _tick_timer >= 1.0:
		_tick_timer = 0.0
		_apply_tick_to_players()


func _apply_tick_to_players() -> void:
	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return
	var players_node := map.get_node_or_null("Players")
	if players_node == null:
		return

	for p in players_node.get_children():
		var p3 := p as Node3D
		if p3 == null:
			continue
		var dx := p3.position.x - position.x
		var dz := p3.position.z - position.z
		if sqrt(dx * dx + dz * dz) <= radius:
			match effect_type:
				"fuego", "veneno":
					if p3.has_method("apply_damage"):
						p3.apply_damage(intensity)
				"curacion":
					if p3.has_method("apply_heal"):
						p3.apply_heal(intensity)
				"hielo":
					p3.set("speed_multiplier", 0.55)
