extends Node2D
## Prop Y-sorted (casas, ruinas) con atenuacion al pasar por detras y animacion ambiental en socavones.

var sprite: Sprite2D
var fade_half_w: float = 54.0
var fade_height: float = 110.0
var enable_occlusion_fade: bool = true
var is_sinkhole_fx: bool = false
var is_waterfall_fx: bool = false

var _alpha: float = 1.0
var _anim_t: float = 0.0
var _motes: Array[Dictionary] = []


func setup_prop(tex: Texture2D, region: Rect2, sprite_scale: Vector2, anchor_offset: Vector2, half_w: float, occ_height: float, do_fade: bool = true) -> void:
	enable_occlusion_fade = do_fade
	fade_half_w = half_w
	fade_height = occ_height
	sprite = Sprite2D.new()
	sprite.texture = tex
	if region.size != Vector2.ZERO:
		sprite.region_enabled = true
		sprite.region_rect = region
	sprite.scale = sprite_scale
	sprite.offset = anchor_offset
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)


func setup_sinkhole(tex: Texture2D, region: Rect2, sprite_scale: Vector2) -> void:
	is_sinkhole_fx = true
	enable_occlusion_fade = false
	setup_prop(tex, region, sprite_scale, Vector2.ZERO, 0.0, 0.0, false)
	for i in range(8):
		_motes.append({
			"ang": i * (TAU / 8.0),
			"rad": randf_range(6.0, 22.0),
			"speed": randf_range(0.5, 1.1),
			"phase": randf_range(0.0, TAU),
		})


func setup_waterfall() -> void:
	is_waterfall_fx = true
	enable_occlusion_fade = false
	var spray := CPUParticles2D.new()
	spray.position = Vector2(0, 12)
	spray.amount = 14
	spray.lifetime = 0.65
	spray.preprocess = 0.35
	spray.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	spray.emission_rect_extents = Vector2(11.0, 2.5)
	spray.direction = Vector2(0, -1)
	spray.spread = 70.0
	spray.initial_velocity_min = 14.0
	spray.initial_velocity_max = 28.0
	spray.gravity = Vector2(0, 68.0)
	spray.scale_amount_min = 1.6
	spray.scale_amount_max = 3.2
	spray.color = Color(0.86, 0.97, 1.0, 0.82)
	add_child(spray)


func _process(delta: float) -> void:
	if is_sinkhole_fx or is_waterfall_fx:
		_anim_t += delta
		queue_redraw()
		return

	if not enable_occlusion_fade or sprite == null:
		return

	var behind := false
	var map := _find_world_map()
	if map:
		var p_node := map.get("local_player") as Node2D
		if p_node:
			var diff := p_node.global_position - global_position
			if absf(diff.x) < fade_half_w and diff.y > -fade_height and diff.y < -4.0:
				behind = true

	var target_a := 0.56 if behind else 1.0
	_alpha = lerpf(_alpha, target_a, clampf(delta * 10.0, 0.0, 1.0))
	sprite.modulate.a = _alpha


func _draw() -> void:
	if is_waterfall_fx:
		# Espuma pulsante y estelas en la base de la cascada acorde al agua del mundo
		for r_idx in range(2):
			var ph := fmod(_anim_t * 1.4 + float(r_idx) * 0.5, 1.0)
			var rx := lerpf(6.0, 16.0, ph)
			var ry := lerpf(2.5, 6.0, ph)
			var al := (1.0 - ph) * 0.65
			draw_arc(Vector2(0, 13), rx, 0.0, TAU, 16, Color(0.88, 0.98, 1.0, al), 1.4)
			draw_set_transform(Vector2(0, 13), 0.0, Vector2(1.0, ry / maxf(rx, 0.1)))
			draw_arc(Vector2.ZERO, rx * 0.8, 0.0, TAU, 14, Color(0.42, 0.82, 0.94, al * 0.7), 1.2)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# Destellos verticales continuos en el borde superior
		for s in range(3):
			var sy := fmod(_anim_t * 28.0 + float(s) * 9.0, 26.0) - 13.0
			var sx := -6.0 + float(s) * 6.0 + sin(_anim_t * 5.0 + s) * 1.5
			draw_line(Vector2(sx, sy), Vector2(sx, sy + 5.0), Color(0.92, 0.99, 1.0, 0.72), 1.5)
		return
	if not is_sinkhole_fx:
		return
	# Bruma sutil y reflejos de cristal/agua subterranea animada en el interior del socavon
	var pulse := 0.5 + 0.5 * sin(_anim_t * 1.8)
	draw_circle(Vector2(0, 4), 16.0 + pulse * 3.0, Color(0.18, 0.56, 0.68, 0.14 + 0.06 * pulse))
	draw_circle(Vector2(2, 5), 8.0, Color(0.32, 0.82, 0.90, 0.18 + 0.08 * pulse))
	for m in _motes:
		var a: float = float(m["ang"]) + _anim_t * float(m["speed"]) * 0.45
		var r: float = float(m["rad"])
		var mx := cos(a) * r * 0.85
		var my := sin(a) * r * 0.55 - fmod(_anim_t * 6.0 + float(m["phase"]), 12.0) + 4.0
		var fade := 0.35 + 0.45 * sin(_anim_t * 2.4 + float(m["phase"]))
		draw_circle(Vector2(mx, my), 1.6, Color(0.58, 0.92, 0.96, clampf(fade, 0.05, 0.75)))


func _find_world_map() -> Node:
	var n := get_parent()
	while n != null:
		if n.has_method("get_elevation_at"):
			return n
		n = n.get_parent()
	return null
