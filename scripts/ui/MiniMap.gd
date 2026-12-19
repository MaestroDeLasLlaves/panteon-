class_name MiniMap
extends Control
## Minimapa táctico (orientado al rumbo del jugador) con calles, tráfico, avisos y ruta GPS.

const SCALE := 0.85          # píxeles por metro
const BG := Color(0.07, 0.1, 0.13, 0.9)

var world: WorldBuilder
var player: PlayerOfficer
var callouts: CalloutManager
var _origin := Vector3.ZERO
var _yaw := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(220, 220)
	size = Vector2(220, 220)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


var _wait := 0.0


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:  # quince veces por segundo basta y redibujar todas las calles cuesta
		_wait = 0.066
		queue_redraw()


func _to_screen(p: Vector3) -> Vector2:
	var rel := p - _origin
	var sx := rel.x * cos(_yaw) - rel.z * sin(_yaw)
	var sy := rel.x * sin(_yaw) + rel.z * cos(_yaw)
	return size * 0.5 + Vector2(sx, sy) * SCALE


func _poly(pts: PackedVector3Array, col: Color, w: float, closed: bool) -> void:
	if pts.size() < 2:
		return
	var arr := PackedVector2Array()
	for p in pts:
		arr.append(_to_screen(p))
	if closed:
		arr.append(arr[0])
	draw_polyline(arr, col, w, true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG, true)
	if world == null or player == null:
		return
	_origin = player.global_position
	_yaw = player.yaw
	var road := Color(0.55, 0.6, 0.66)
	_poly(world.ring_center, road, 9.0 * SCALE * 0.9, true)
	for r in world.cross_roads:
		_poly(r, road, 7.0, false)
	var circ := PackedVector3Array()
	for i in 41:
		var a := TAU * float(i) / 40.0
		circ.append(Vector3(WorldBuilder.ROUND_R * cos(a), 0, -WorldBuilder.ROUND_R * sin(a)))
	_poly(circ, road, 6.0, false)
	if world.chunks != null:
		var reach := size.x / SCALE
		var here := Vector2(_origin.x, _origin.z)
		for r in world.chunks.roads.roads:
			if not (r.rect as Rect2).grow(reach).has_point(here):
				continue
			var seg := PackedVector3Array()
			for p in r.pts:
				if absf(p.x - _origin.x) < reach and absf(p.z - _origin.z) < reach:
					seg.append(p)
				else:
					_poly(seg, road, float(r.width) * SCALE * 0.7, false)
					seg = PackedVector3Array()
			_poly(seg, road, float(r.width) * SCALE * 0.7, false)
		for s in world.chunks.gen.sites:
			var sp := _to_screen(s.pos)
			if Rect2(Vector2.ZERO, size).has_point(sp):
				draw_circle(sp, 4.0, Color(0.95, 0.75, 0.35))
				draw_string(ThemeDB.fallback_font, sp + Vector2(6, 4), String(s.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.95, 0.9, 0.8))
	draw_circle(_to_screen(world.station_pos), 7.0, Color(0.3, 0.55, 1.0))
	if world.chunks != null:
		var zone := world.chunks.settlements.zone_at(_origin)
		draw_rect(Rect2(0, size.y - 48, size.x, 18), Color(0, 0, 0, 0.6), true)
		draw_string(ThemeDB.fallback_font, Vector2(26, size.y - 35), String(zone.title), HORIZONTAL_ALIGNMENT_CENTER, size.x - 52, 11, Color.WHITE)
	for c in get_tree().get_nodes_in_group("traffic_cars"):
		var cp := _to_screen((c as Node3D).global_position)
		if Rect2(Vector2.ZERO, size).has_point(cp):
			var col := Color(0.75, 0.75, 0.78)
			if (c as TrafficCar).state == TrafficCar.State.FLEEING:
				col = Color(1.0, 0.3, 0.25)
			elif (c as TrafficCar).support_kind != "":
				col = Color(0.3, 0.9, 0.5)
			draw_circle(cp, 3.0, col)
	if callouts != null:
		_poly(callouts.gps_route, Color(0.2, 0.95, 0.9), 3.0, false)
		if not callouts.active.is_empty():
			var tp := _to_screen(callouts.active.pos)
			tp = tp.clamp(Vector2(8, 8), size - Vector2(8, 8))
			draw_circle(tp, 7.0, Color(1.0, 0.75, 0.15))
			draw_circle(tp, 3.0, Color(0.1, 0.1, 0.1))
	var c0 := size * 0.5
	var tri := PackedVector2Array([c0 + Vector2(0, -9), c0 + Vector2(6, 7), c0 + Vector2(-6, 7)])
	draw_colored_polygon(tri, Color(1, 1, 1))
	draw_string(ThemeDB.fallback_font, Vector2(size.x * 0.5 - 4.0, 18), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.8, 0.3))
