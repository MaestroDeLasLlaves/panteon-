extends Node3D
## Objeto fisico 3D flotante en el suelo generado por Gemini o la Forja Libre.

const TOON_3D := preload("res://world/ToonAssets3D.gd")

var item_name: String = "Reliquia"
var item_effect: String = "Efecto misterioso"
var item_color: Color = Color("#ffd166")
var _pulse: float = 0.0
var _gem: MeshInstance3D


func _ready() -> void:
	var shadow := TOON_3D.create_shadow_disc(0.28)
	add_child(shadow)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = item_color
	mat.emission_enabled = true
	mat.emission = item_color
	mat.emission_energy_multiplier = 1.2
	mat.roughness = 0.25

	_gem = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.32, 0.32, 0.32)
	_gem.mesh = box
	_gem.material_override = mat
	_gem.position = Vector3(0, 0.45, 0)
	_gem.rotation_degrees = Vector3(35, 45, 0)
	add_child(_gem)

	var lbl := Label3D.new()
	lbl.text = item_name
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 22
	lbl.pixel_size = 0.008
	lbl.modulate = item_color
	lbl.outline_size = 6
	lbl.position = Vector3(0, 0.95, 0)
	add_child(lbl)


func _process(delta: float) -> void:
	_pulse += delta * 3.5
	if _gem:
		_gem.position.y = 0.45 + sin(_pulse) * 0.10
		_gem.rotation.y += delta * 2.2

	var players_node := get_parent().get_parent().get_node_or_null("Players") if get_parent() and get_parent().get_parent() else null
	if players_node:
		for p in players_node.get_children():
			var p3 := p as Node3D
			if p3 and p3.get("role") != WorldState.Role.DIOS:
				var dx := p3.position.x - position.x
				var dz := p3.position.z - position.z
				if sqrt(dx * dx + dz * dz) < 1.1:
					if p3.has_method("add_item"):
						p3.add_item(item_name, item_effect, item_color.to_html())
						WorldState.add_chronicle("[BOTIN] %s recogio '%s'" % [p3.get("player_name"), item_name])
					queue_free()
					return
