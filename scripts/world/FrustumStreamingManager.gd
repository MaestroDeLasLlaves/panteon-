class_name FrustumStreamingManager
extends Node
## Oculta lo que queda fuera del cono de visión o más allá de view_distance, y pausa la
## animación/IA ligera de NPC lejanos. Las colisiones no se tocan.

@export var view_distance := 520.0
@export var npc_distance := 140.0
const INTERVAL := 0.15

var chunks: ChunkManager
var _t := 0.0
var hidden_chunks := 0


func _process(delta: float) -> void:
	_t += delta
	if _t < INTERVAL or chunks == null:
		return
	_t = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var planes := cam.get_frustum()
	var eye := cam.global_position
	hidden_chunks = 0
	var half := ChunkManager.SIZE * 0.5
	for k: Vector2i in chunks.chunks:
		var node := chunks.chunks[k] as Node3D
		var c := Vector3((k.x + 0.5) * ChunkManager.SIZE, 60.0, (k.y + 0.5) * ChunkManager.SIZE)
		var flat := Vector2(c.x - eye.x, c.z - eye.z).length()
		var show := flat < view_distance + half
		if show and flat > ChunkManager.SIZE * 1.2:  # los vecinos siempre visibles (sombras)
			show = _box_in_frustum(planes, c, Vector3(half + 16.0, 260.0, half + 16.0))
		if node.visible != show:
			node.visible = show
		if not show:
			hidden_chunks += 1
	_cull_cars(cam, eye)
	for n in get_tree().get_nodes_in_group("streamable"):
		var obj := n as Node3D
		var dist := obj.global_position.distance_to(eye)
		var seen := dist < view_distance and (dist < 12.0 or cam.is_position_in_frustum(obj.global_position + Vector3(0, 1.0, 0)))
		obj.visible = seen
		obj.process_mode = Node.PROCESS_MODE_INHERIT if dist < npc_distance else Node.PROCESS_MODE_DISABLED


func _cull_cars(cam: Camera3D, eye: Vector3) -> void:
	for n in get_tree().get_nodes_in_group("traffic_cars"):  # solo dibujo: su IA sigue activa
		var car := n as Node3D
		var dist := car.global_position.distance_to(eye)
		car.visible = dist < 16.0 or (dist < view_distance and cam.is_position_in_frustum(car.global_position + Vector3(0, 1.0, 0)))


func _box_in_frustum(planes: Array[Plane], c: Vector3, ext: Vector3) -> bool:
	for p in planes:  # las normales apuntan hacia fuera
		var r := ext.x * absf(p.normal.x) + ext.y * absf(p.normal.y) + ext.z * absf(p.normal.z)
		if p.distance_to(c) > r:
			return false
	return true
