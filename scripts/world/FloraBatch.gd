class_name FloraBatch
extends MultiMeshInstance3D
## MultiMesh de vegetación que obedece la densidad y la distancia del preset gráfico.

var is_grass := false
var near_only := false    # árbol detallado: solo de cerca
var far_only := false     # árbol sencillo: solo de lejos


func _ready() -> void:
	add_to_group("flora_mm")
	apply_gfx()


func apply_gfx() -> void:
	var total := multimesh.instance_count
	var lod := FloraLibrary.LOD * clampf(float(GraphicsScaler.value("density")) + 0.15, 0.5, 1.2)
	if near_only:
		visibility_range_end = lod
	if far_only:
		visibility_range_begin = lod
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_grass:
		multimesh.visible_instance_count = int(total * float(GraphicsScaler.value("density")))
		visibility_range_end = GraphicsScaler.value("grass_range")
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		multimesh.visible_instance_count = int(total * clampf(float(GraphicsScaler.value("density")) + 0.2, 0.0, 1.0))
