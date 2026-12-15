extends RefCounted
## Catalogo centralizado de modelos 3D Quaternius CC0 con cache, cel-shading Toon,
## personalizacion de colores en personajes y control unificado de animaciones.

const CHARACTER_MODELS := {
	"Adventurer": {"path": "res://assets/models/quaternius/characters/Adventurer.gltf", "scale": 0.72, "label": "Aventurero", "sex": 0},
	"Warrior": {"path": "res://assets/models/quaternius/characters/Warrior.gltf", "scale": 0.45, "label": "Guerrero", "sex": 0},
	"Ranger": {"path": "res://assets/models/quaternius/characters/Ranger.gltf", "scale": 0.45, "label": "Explorador", "sex": 0},
	"Rogue": {"path": "res://assets/models/quaternius/characters/Rogue.gltf", "scale": 0.45, "label": "Picaro", "sex": 0},
	"Cleric": {"path": "res://assets/models/quaternius/characters/Cleric.gltf", "scale": 0.45, "label": "Clerigo", "sex": 0},
	"Monk": {"path": "res://assets/models/quaternius/characters/Monk.gltf", "scale": 0.45, "label": "Monje", "sex": 0},
	"Wizard": {"path": "res://assets/models/quaternius/characters/Wizard.gltf", "scale": 0.45, "label": "Mago", "sex": 0},
	"King": {"path": "res://assets/models/quaternius/characters/King.gltf", "scale": 0.72, "label": "Monarca", "sex": 0},
	"Farmer": {"path": "res://assets/models/quaternius/characters/Farmer.gltf", "scale": 0.72, "label": "Aldeano", "sex": 0},
	"Worker": {"path": "res://assets/models/quaternius/characters/Worker.gltf", "scale": 0.72, "label": "Artesano", "sex": 0},
	"Woman_Adventurer": {"path": "res://assets/models/quaternius/characters/Woman_Adventurer.gltf", "scale": 0.72, "label": "Aventurera", "sex": 1},
	"Woman_Medieval": {"path": "res://assets/models/quaternius/characters/Woman_Medieval.gltf", "scale": 0.72, "label": "Doncella", "sex": 1},
	"Woman_Witch": {"path": "res://assets/models/quaternius/characters/Woman_Witch.gltf", "scale": 0.72, "label": "Hechicera", "sex": 1},
	"Woman_Worker": {"path": "res://assets/models/quaternius/characters/Woman_Worker.gltf", "scale": 0.72, "label": "Aldeana", "sex": 1},
}

const MOB_MODELS := {
	"Cerdo": {"path": "res://assets/models/quaternius/mobs/Pig.gltf", "scale": 0.45},
	"Ciervo": {"path": "res://assets/models/quaternius/mobs/Deer.gltf", "scale": 0.30},
	"Ave": {"path": "res://assets/models/quaternius/mobs/Chicken.gltf", "scale": 0.38},
	"Lobo": {"path": "res://assets/models/quaternius/mobs/Wolf.gltf", "scale": 0.28},
	"Slime": {"path": "res://assets/models/quaternius/mobs/GreenBlob.gltf", "scale": 0.45},
	"Esqueleto": {"path": "res://assets/models/quaternius/mobs/Skull.gltf", "scale": 0.56},
	"Golem": {"path": "res://assets/models/quaternius/mobs/Yeti.gltf", "scale": 0.58},
	"Caballo": {"path": "res://assets/models/quaternius/mobs/Horse.gltf", "scale": 0.30},
}

const VILLAGE_MODELS := {
	"House_1": {"path": "res://assets/models/quaternius/village/House_1.gltf", "scale": 2.45},
	"House_2": {"path": "res://assets/models/quaternius/village/House_2.gltf", "scale": 2.15},
	"House_3": {"path": "res://assets/models/quaternius/village/House_3.gltf", "scale": 2.15},
	"TownCenter": {"path": "res://assets/models/quaternius/village/TownCenter.gltf", "scale": 2.40},
	"Market": {"path": "res://assets/models/quaternius/village/Market.gltf", "scale": 2.10},
	"Windmill": {"path": "res://assets/models/quaternius/village/Windmill.gltf", "scale": 2.35},
	"Temple": {"path": "res://assets/models/quaternius/village/Temple.gltf", "scale": 1.35},
	"Temple_Altar": {"path": "res://assets/models/quaternius/village/Temple.gltf", "scale": 0.72},
	"WatchTower": {"path": "res://assets/models/quaternius/village/WatchTower.gltf", "scale": 1.25},
	"Wall": {"path": "res://assets/models/quaternius/village/Wall.gltf", "scale": 0.92},
	"Mine": {"path": "res://assets/models/quaternius/village/Mine.gltf", "scale": 1.85},
	"Crate": {"path": "res://assets/models/quaternius/village/Crate.gltf", "scale": 5.2},
	"Barrel": {"path": "res://assets/models/quaternius/village/Barrel.gltf", "scale": 5.0},
}

const NATURE_MODELS := {
	"PineTree": {"path": "res://assets/models/quaternius/nature/PineTree.gltf", "scale": 3.5},
	"Tree_1": {"path": "res://assets/models/quaternius/nature/Tree_1.gltf", "scale": 2.7},
	"Tree_2": {"path": "res://assets/models/quaternius/nature/Tree_2.gltf", "scale": 2.7},
	"Rock_1": {"path": "res://assets/models/quaternius/nature/Rock_1.gltf", "scale": 1.45},
	"Rock_2": {"path": "res://assets/models/quaternius/nature/Rock_2.gltf", "scale": 1.45},
	"Rock_Group": {"path": "res://assets/models/quaternius/nature/Rock_Group.gltf", "scale": 1.3},
}

static var _scene_cache: Dictionary = {}


static func _load_scene(res_path: String) -> PackedScene:
	if _scene_cache.has(res_path):
		return _scene_cache[res_path]
	var pk := load(res_path) as PackedScene
	if pk:
		_scene_cache[res_path] = pk
	return pk


static func _apply_toon_shading(node: Node, tint: Color = Color.WHITE) -> void:
	var q: Array[Node] = [node]
	while not q.is_empty():
		var cur: Node = q.pop_front()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if mi.mesh:
				for s in range(mi.mesh.get_surface_count()):
					var orig := mi.get_active_material(s)
					if orig is StandardMaterial3D:
						var dup := orig.duplicate() as StandardMaterial3D
						dup.resource_name = orig.resource_name
						dup.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
						dup.specular_mode = BaseMaterial3D.SPECULAR_TOON
						dup.roughness = 0.88
						dup.metallic_specular = 0.12
						if tint != Color.WHITE:
							dup.albedo_color = dup.albedo_color * tint
						mi.set_surface_override_material(s, dup)
		for ch in cur.get_children():
			q.append(ch)


static func spawn_character(model_id: String, profile: Dictionary = {}) -> Node3D:
	var key := model_id if CHARACTER_MODELS.has(model_id) else "Adventurer"
	var cfg: Dictionary = CHARACTER_MODELS[key]
	var pk := _load_scene(str(cfg["path"]))
	if pk == null:
		return Node3D.new()
	var inst := pk.instantiate() as Node3D
	var sc := float(cfg.get("scale", 0.72))
	inst.scale = Vector3(sc, sc, sc)
	_apply_toon_shading(inst)
	if not profile.is_empty():
		apply_character_palette(inst, profile)
	return inst


static func apply_character_palette(root: Node3D, profile: Dictionary) -> void:
	var skin_col: Color = profile.get("skin_tone", Color("#f2c29b"))
	var hair_col: Color = profile.get("hair_color", Color("#6e482e"))
	var cloth_a: Color = profile.get("cloth_color_a", Color("#3b6492"))
	var cloth_b: Color = profile.get("cloth_color_b", Color("#7c5438"))
	var eye_col: Color = profile.get("left_eye_color", Color("#2b2426"))

	var q: Array[Node] = [root]
	while not q.is_empty():
		var cur: Node = q.pop_front()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				for s in range(mi.mesh.get_surface_count()):
					var m := mi.get_active_material(s)
					if not (m is StandardMaterial3D):
						continue
					var sm := m as StandardMaterial3D
					var mname := sm.resource_name.to_lower()
					if mname == "" and mi.mesh.surface_get_material(s):
						mname = mi.mesh.surface_get_material(s).resource_name.to_lower()
					if mname == "skin":
						sm.albedo_color = skin_col
					elif mname.begins_with("hair") or mname == "eyebrows" or mname == "moustache":
						sm.albedo_color = hair_col
					elif mname == "eye":
						sm.albedo_color = eye_col
					elif mname in ["green", "blue", "red", "purple", "lightblue", "white", "worker_yellow"]:
						sm.albedo_color = cloth_a
					elif mname in ["lightgreen", "beige", "brown", "brown2", "brown_02", "darkbrown", "lightbrown", "worker_vest"]:
						sm.albedo_color = cloth_b
		for ch in cur.get_children():
			q.append(ch)


static func spawn_mob(kind: String) -> Node3D:
	var key := kind if MOB_MODELS.has(kind) else "Wolf"
	var cfg: Dictionary = MOB_MODELS[key]
	var pk := _load_scene(str(cfg["path"]))
	if pk == null:
		return Node3D.new()
	var inst := pk.instantiate() as Node3D
	var sc := float(cfg.get("scale", 0.45))
	inst.scale = Vector3(sc, sc, sc)
	_apply_toon_shading(inst)
	return inst


static func spawn_village(kind: String) -> Node3D:
	var cfg: Dictionary = VILLAGE_MODELS.get(kind, VILLAGE_MODELS["House_1"])
	var pk := _load_scene(str(cfg["path"]))
	if pk == null:
		return Node3D.new()
	var inst := pk.instantiate() as Node3D
	var sc := float(cfg.get("scale", 2.2))
	inst.scale = Vector3(sc, sc, sc)
	_apply_toon_shading(inst)
	return inst


static func spawn_nature(kind: String, tint: Color = Color.WHITE) -> Node3D:
	var cfg: Dictionary = NATURE_MODELS.get(kind, NATURE_MODELS["Tree_1"])
	var pk := _load_scene(str(cfg["path"]))
	if pk == null:
		return Node3D.new()
	var inst := pk.instantiate() as Node3D
	var sc := float(cfg.get("scale", 2.5))
	inst.scale = Vector3(sc, sc, sc)
	_apply_toon_shading(inst, tint)
	return inst


static func find_animation_player(root: Node) -> AnimationPlayer:
	if root == null:
		return null
	var q: Array[Node] = [root]
	while not q.is_empty():
		var cur: Node = q.pop_front()
		if cur is AnimationPlayer:
			return cur as AnimationPlayer
		for ch in cur.get_children():
			q.append(ch)
	return null


static func play_anim(ap: AnimationPlayer, candidates: Array[String], speed: float = 1.0, looping: bool = true) -> String:
	if ap == null:
		return ""
	for anim_name in candidates:
		if ap.has_animation(anim_name):
			var anim := ap.get_animation(anim_name)
			if anim:
				anim.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
			if ap.current_animation != anim_name or not looping:
				ap.play(anim_name, 0.14, speed)
			else:
				ap.speed_scale = speed
			return anim_name
	return ""
