class_name WorldGenerator
extends RefCounted
## Relieve y biomas deterministas. height() es una función global: los bordes de dos chunks
## vecinos se calculan igual, así que no hay grietas. La ciudad inicial queda completamente llana.

const SEA_LEVEL := -2.0
const DAM_Z := -930.0           # presa sobre el río: aguas arriba el embalse
const RESERVOIR_LEVEL := 16.0
const HALF_WORLD := 2048.0     # semilado de la región de origen (hidrología); el mundo no tiene borde
const HOME_IN := 1500.0         # dentro, el mapa diseñado; fuera, relieve continental infinito
const HOME_OUT := 2100.0
const CORE := 148.0             # semilado de la zona llana central (la ciudad inicial de San Lorenzo)

var seed_: int
var river_base_x := 540.0
var coast_base_z := 930.0
var desert_dir := 1.0
var _river_phase := 0.0
var _seed_off := Vector2.ZERO
var _mtn_skew := 0.0
var sites: Array = []           # los rellena BiomeEconomyPlanner (terreno explanado)
var roads: RoadNetworkGenerator # explanación de calzadas
var parking: ParkingDirector    # aparcamientos urbanos, portuarios y subterráneos
var hydro: HydrologyPlanner     # cauces y lagos
var lots: LotConnector          # cimentaciones de edificios
var _peri := FastNoiseLite.new()
var settlements: SettlementDirector  # explanación de pueblos y ciudades
var _cont := FastNoiseLite.new()
var _mask := FastNoiseLite.new()
var _river2 := FastNoiseLite.new()
var _isle := FastNoiseLite.new()
var _hills := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _warp := FastNoiseLite.new()
var _humid := FastNoiseLite.new()
var _cont_warp := FastNoiseLite.new()
var _riv_warp := FastNoiseLite.new()


func _init(world_seed: int = 20260515) -> void:
	seed_ = world_seed
	var sr := RandomNumberGenerator.new()
	sr.seed = world_seed ^ 0x4E6D
	river_base_x = sr.randf_range(490.0, 740.0)
	coast_base_z = sr.randf_range(820.0, 1020.0)
	desert_dir = 1.0 if sr.randf() < 0.5 else -1.0
	_river_phase = sr.randf() * TAU
	_mtn_skew = sr.randf_range(-0.22, 0.22)
	_seed_off = Vector2(sr.randf_range(-9000.0, 9000.0), sr.randf_range(-9000.0, 9000.0))
	for cfg in [[_hills, 0, 0.0036, 4], [_ridge, 1, 0.0022, 5], [_warp, 2, 0.0011, 3], [_humid, 3, 0.0017, 3]]:
		var n: FastNoiseLite = cfg[0]
		n.seed = world_seed + int(cfg[1])
		n.frequency = cfg[2]
		n.fractal_octaves = cfg[3]
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_peri.seed = world_seed + 9
	_peri.frequency = 0.0075
	_peri.fractal_octaves = 3
	_cont.seed = world_seed + 21
	_cont.frequency = 0.00019
	_cont.fractal_octaves = 4
	_mask.seed = world_seed + 22
	_mask.frequency = 0.00033
	_mask.fractal_octaves = 3
	_river2.seed = world_seed + 23
	_river2.frequency = 0.00045
	_river2.fractal_octaves = 3
	_isle.seed = world_seed + 24
	_isle.frequency = 0.0017
	_isle.fractal_octaves = 3
	_cont_warp.seed = world_seed + 31
	_cont_warp.frequency = 0.00035
	_cont_warp.fractal_octaves = 3
	_riv_warp.seed = world_seed + 32
	_riv_warp.frequency = 0.0021
	_riv_warp.fractal_octaves = 2


func river_x(z: float) -> float:
	return river_base_x + 92.0 * sin(z / 270.0 + _river_phase) + 36.0 * sin(z / 101.0 + _river_phase * 1.7)


func river_distance(x: float, z: float) -> float:
	return absf(x - river_x(z)) if z > -1600.0 else 1.0e6


func water_level(x: float, z: float) -> float:
	if hydro != null:
		var fresh := hydro.level_at(x, z)
		if not is_nan(fresh):
			return fresh
	return main_water_level(x, z)


## Solo mar, río principal y embalse.
func main_water_level(x: float, z: float) -> float:
	if z < DAM_Z and z > -HOME_OUT and river_distance(x, z) < 130.0:
		return RESERVOIR_LEVEL
	return SEA_LEVEL


func coast_z(x: float) -> float:
	return coast_base_z + 115.0 * _warp.get_noise_2d(x * 1.6 + _seed_off.x * 0.05, 77.0 + _seed_off.y * 0.05)


## 1 dentro del mapa diseñado, 0 en el mundo continental.
func home_weight(x: float, z: float) -> float:
	return 1.0 - smoothstep(HOME_IN, HOME_OUT, maxf(absf(x), absf(z)))


func _cont_at(sx: float, sz: float) -> float:
	# Explicit smooth warp avoids Godot 4.8 FastNoiseLite domain_warp sub-metre aliasing jitter.
	var wx := _cont_warp.get_noise_2d(sx, sz) * 620.0
	var wz := _cont_warp.get_noise_2d(sx + 4711.3, sz - 3197.7) * 620.0
	return _cont.get_noise_2d(sx + wx, sz + wz) + 0.06


func _river2_at(sx: float, sz: float) -> float:
	var wx := _riv_warp.get_noise_2d(sx, sz) * 180.0
	var wz := _riv_warp.get_noise_2d(sx - 3517.1, sz + 5283.9) * 180.0
	return absf(_river2.get_noise_2d(sx + wx, sz + wz))


func _outer_mountain(x: float, z: float) -> float:
	var sx := x + _seed_off.x
	var sz := z + _seed_off.y
	return smoothstep(0.08, 0.42, _mask.get_noise_2d(sx, sz)) * smoothstep(0.02, 0.2, _cont_at(sx, sz))


func _home_mountain(x: float, z: float) -> float:
	return smoothstep(420.0, 1040.0, -z + x * _mtn_skew + 150.0 * _warp.get_noise_2d(x, z))


func mountain_amount(x: float, z: float) -> float:
	var w := home_weight(x, z)
	return lerpf(_outer_mountain(x, z) if w < 1.0 else 0.0, _home_mountain(x, z) if w > 0.0 else 0.0, w)


func desert_amount(x: float, z: float) -> float:
	var w := home_weight(x, z)
	var home := smoothstep(620.0, 920.0, x * desert_dir + 130.0 * _warp.get_noise_2d(z, x)) if w > 0.0 else 0.0
	var outer := smoothstep(0.16, 0.38, -_humid.get_noise_2d((x + _seed_off.x) * 0.22, (z + _seed_off.y) * 0.22)) if w < 1.0 else 0.0
	return lerpf(outer, home, w) * (1.0 - mountain_amount(x, z))


## Relieve continental: océano, islas, llanuras, ríos y cordilleras.
func outer_height(x: float, z: float) -> float:
	var sx := x + _seed_off.x
	var sz := z + _seed_off.y
	var c := _cont_at(sx, sz)
	if c < -0.05:
		var depth := lerpf(-3.0, -32.0, smoothstep(0.05, 0.4, -c))
		var isle := _isle.get_noise_2d(sx, sz)
		if isle > 0.34:
			depth = minf(14.0, depth + (isle - 0.34) * 95.0)
		return depth
	var land := smoothstep(-0.05, 0.05, c)
	var h := lerpf(-3.0, 3.5, land) + _hills.get_noise_2d(sx, sz) * 8.0 * land
	var m := _outer_mountain(x, z)
	if m > 0.0:
		var r := _ridge.get_noise_2d(sx * 0.55, sz * 0.55) * 0.5 + 0.5
		h += m * (14.0 + r * r * 150.0 + _hills.get_noise_2d(sx * 3.0, sz * 3.0) * 7.0)
	var rv := _river2_at(sx, sz)
	if rv < 0.05 and m < 0.35 and h < 26.0:
		h = lerpf(h, -4.5, smoothstep(0.05, 0.014, rv) * (1.0 - m * 2.8))
	return h


func _core_weight(x: float, z: float) -> float:
	return smoothstep(CORE, CORE + 170.0, maxf(absf(x), absf(z)))


## Relieve natural con sus cauces, sin explanaciones.
func base_height(x: float, z: float) -> float:
	var h := raw_height(x, z)
	return h if hydro == null else hydro.carve(x, z, h)


func base_height_uncarved(x: float, z: float) -> float:
	return raw_height(x, z)


func raw_height(x: float, z: float) -> float:
	var hw := home_weight(x, z)
	if hw >= 1.0:
		return home_height(x, z)
	if hw <= 0.0:
		return outer_height(x, z)
	return lerpf(outer_height(x, z), home_height(x, z), hw)


func home_height(x: float, z: float) -> float:
	var w := _core_weight(x, z)
	if w <= 0.0:
		return 0.0
	var h := _hills.get_noise_2d(x, z) * 9.0
	var m := _home_mountain(x, z)
	if m > 0.0:
		var r := _ridge.get_noise_2d(x, z) * 0.5 + 0.5
		h += m * (22.0 + r * r * 135.0 + _hills.get_noise_2d(x * 3.0, z * 3.0) * 9.0)
	var d := smoothstep(620.0, 920.0, x * desert_dir + 130.0 * _warp.get_noise_2d(z, x)) * (1.0 - m)
	if d > 0.0:
		h = lerpf(h, 2.0 + absf(sin((x + z * 0.4) / 37.0 + _warp.get_noise_2d(x, z) * 5.0)) * 4.5, d * 0.85)
	# colinas y lomas periurbanas entre la ciudad inicial y el campo
	var ring := 1.0 - smoothstep(420.0, 860.0, Vector2(x, z).length())
	if ring > 0.0:
		h += ring * maxf(0.0, _peri.get_noise_2d(x, z) * 16.0 + 2.8)
	var cz := coast_z(x)
	var sea := smoothstep(cz - 150.0, cz + 60.0, z)
	h = lerpf(h, -10.0, sea)
	# cauce del río (garganta en la montaña)
	var rd := river_distance(x, z)
	var width := 20.0
	var bank := 34.0 + maxf(h, 0.0) * 1.4
	if z < DAM_Z:
		width = 70.0
	if rd < width + bank:
		var floor_y := 9.0 if z < DAM_Z else SEA_LEVEL - 4.0
		h = lerpf(minf(h, floor_y), h, smoothstep(width, width + bank, rd))
	return h * w


## Terreno con la explanación de poblaciones y recintos, sin carreteras.
func ground(x: float, z: float) -> float:
	var h := base_height(x, z)
	if settlements != null:
		h = settlements.level(x, z, h)
	for s in sites:
		var p: Vector3 = s.pos
		var dx := x - p.x
		var dz := z - p.z
		var r: float = s.radius
		var d2 := dx * dx + dz * dz
		if d2 < r * r * 2.6:
			var t := smoothstep(r, r * 1.6, sqrt(d2))
			# los muelles no rellenan el mar
			if not (s.coastal and h < SEA_LEVEL - 0.3 and z > s.pos.z):
				h = lerpf(p.y, h, t)
	return h


func height(x: float, z: float) -> float:
	var h := ground(x, z)
	if roads != null:
		h = roads.flatten(x, z, h)
	if parking != null:
		h = parking.flatten(x, z, h)
	if lots != null:
		h = lots.level(x, z, h)
	return h


## Cota superficial visible (calzada si hay vía/glorieta en este punto, o terreno).
func surface_height(x: float, z: float) -> float:
	var h := height(x, z)
	return roads.surface_height(x, z, h) if roads != null else h


func biome(x: float, z: float) -> String:
	if maxf(absf(x), absf(z)) < CORE + 90.0:
		return "urbano"
	if home_weight(x, z) > 0.5:
		if z > coast_z(x) - 230.0:
			return "costa"
	elif outer_height(x, z) < 2.5:
		return "costa"
	if mountain_amount(x, z) > 0.45:
		return "montana"
	if desert_amount(x, z) > 0.5:
		return "desierto"
	return "llanura"


func park_noise(x: float, z: float) -> float:
	return _peri.get_noise_2d(x * 0.7 + 531.0, z * 0.7 - 217.0)


## Color base del terreno según bioma y humedad (la roca, arena y nieve las añade el shader).
func ground_color(x: float, z: float) -> Color:
	var sx := x + _seed_off.x * (1.0 - home_weight(x, z))
	var sz := z + _seed_off.y * (1.0 - home_weight(x, z))
	var humid := _humid.get_noise_2d(sx, sz) * 0.5 + 0.5
	var c := Color("#4f7a34").lerp(Color("#7d8c3f"), clampf(1.4 - humid * 2.0, 0.0, 1.0))
	var farm := smoothstep(350.0, 620.0, -x * desert_dir) * home_weight(x, z)
	if farm <= 0.0:  # fuera del origen, los cultivos van por comarcas
		farm = smoothstep(0.2, 0.32, _humid.get_noise_2d(sx * 0.3 + 900.0, sz * 0.3))
	if farm > 0.0:  # parcelas de cultivo
		var cell := hash(Vector2i(floori(x / 64.0), floori(z / 48.0))) % 5
		var crops := [Color("#c2a14e"), Color("#6f9136"), Color("#8a6a42"), Color("#9aa84a"), Color("#57803a")]
		c = c.lerp(crops[cell], farm * 0.85)
	c = c.lerp(Color("#3f5e33"), mountain_amount(x, z))
	c = c.lerp(Color("#a8874f"), desert_amount(x, z))
	return c
