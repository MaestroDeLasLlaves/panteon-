# Traspaso del proyecto · Simulador Policial España

Documento para seguir en otro chat o con otra IA. Estado a **2026-12-16**.

## 0. Texto para pegar en el chat nuevo

> Vas a continuar un juego en Godot 4.8: `E:\LocalAI\proyectos\Juego_Emergencias_Pruebas`.
> Antes de tocar nada lee `docs/TRASPASO.md` entero y después `docs/LEEME.md`.
> Respóndeme en español.

Si la otra IA no puede leer tu disco, adjúntale este archivo, `docs/LEEME.md` y los scripts que vaya a modificar.

## 1. Qué es

Simulador de patrulla (Policía Nacional / Guardia Civil) estilo FivePD: España, 3D low-poly con aspiración a más calidad,
mundo que se genera solo conforme avanzas y no acaba. Godot 4.8 (Forward+), todo en GDScript; modelos hechos con Blender
por scripts de Python. No es un repositorio git.

## 2. Cómo quiere trabajar el usuario

- Habla en español, informal; hay que responder en español.
- Los encargos grandes vienen por **bloques**: hacer el pedido y esperar el visto bueno antes del siguiente.
- Revisa con capturas y jugando: enseñarle imágenes y decir claramente qué no está hecho.
- Referencias que ha dado: FivePD, Los Sims 4 (personajes), GTA V / Los Santos (ciudades), GTA VI (calidad general).
- **Descargar cualquier archivo requiere su permiso** (decir nombre, origen y tamaño).
- Suele tener el editor de Godot abierto: no cerrarlo, y recordarle que recargue el proyecto antes de guardar.
- GPU AMD RX 6600: evitar MSAA y medir con `gfx=0`.

## 3. Ejecutar y controles

    E:\LocalAI\bin\godot.cmd --path E:\LocalAI\proyectos\Juego_Emergencias_Pruebas

A pie: WASD, Shift correr, Espacio saltar, Ctrl agacharse, V 1ª/3ª persona, E interactuar, F entrar/salir del coche,
1-5 armas, H enfundar, botón derecho apuntar, R recargar, B saludo, N alto, C chaleco, G conos/V-16, T recoger.
Coche: Q modo de luces (0-3), R sirena, X bocina, L faros, Espacio freno de mano.
General: Tab MDT, F2 editor de personaje, F3 calidad gráfica, F4 clima, Esc ratón.

Parada de tráfico: ponerse detrás de un coche con las luces en modo 2 o 3; cuando pare, E en la ventanilla.

## 4. Lo que está hecho

| Área | Contenido |
|---|---|
| Base | Agente jugable, patrulla CNP/GC con suspensión y puertas animadas, interiores de coche, paradas de tráfico completas (documentos, alcoholemia, cacheo, multa, detención), avisos 091/062, MDT, HUD, minimapa |
| Personajes (Salto 3D, bloque 1) | Modelos realistas CC0, editor estilo Sims, pelo/barba con shader, ropa, estilos de andar distintos |
| Armas | Pistola, táser, defensa, subfusil, escopeta; animaciones de manejo |
| Mundo | Infinito por chunks, pueblos/ciudades/metrópolis, carreteras jerárquicas, rotondas, puentes, ríos, mar, islas con ferry, biomas, fichas de zona |
| Ciudades | Manzanas modulares irregulares con tamaño según barrio, centro inicial denso, calles peatonales, esquinas vivas/achaflanadas/redondas, portales en fachada, comercios con rótulo según barrio |
| Edificios | Casas y naves en las que se entra, puertas y ventanas rompibles, interiores bajo demanda |
| Gráficos (Evolución visual, bloque 1) | Charcos por material, agua, ACES, sonda de reflejos, SDFGI en Alto/Ultra, clima, vegetación |
| Vida (bloque 2) | Peatones con identidad, reyertas y hurtos, tráfico por demanda, infractores, vehículos por zona |
| Ferrocarril (bloque 3) | Cercanías, mercancías, tranvía, pasos a nivel |
| Conducción IA | Conductor visible, sin conductor no avanza, rodea obstáculos, volantazos, choques, perfiles agresivo/veloz/ebrio/temerario |
| Sonido | Sirenas, motor y pasos **sintetizados** (admite grabaciones en `assets/audio`) |

## 5. Mapa del código (`scripts/`)

**systems/**
- `Main.gd` arranque, selector de cuerpo y modos de prueba · `GameState.gd` (autoload) estado, personas ficticias
- `PlayerOfficer.gd` jugador · `VehicleSystems.gd` patrulla · `VehicleInteraction.gd` puertas/maletero
- `WorldBuilder.gd` zona inicial · `SidewalkBuilder.gd` aceras, cebras, mobiliario
- `TrafficCar.gd` coche IA · `TrafficAI.gd` tráfico del centro y reserva de conductores · `SmartTrafficDirectorAI.gd` tráfico en carreteras
- `TrafficStopManager.gd` paradas · `CalloutManager.gd` avisos · `MDTSystem.gd` tablet
- `NPCManager.gd`, `SocialDirectorAI.gd` peatones · `WeaponSystem.gd` armas
- `AtmosphereSystem.gd` clima · `GraphicsKit.gd`, `GraphicsScaler.gd`, `VisualOverhaul.gd` calidad · `PuddleSystem.gd` charcos
- `AudioBank.gd`, `SirenSynth.gd`, `EngineAudio.gd` sonido · `TrainController.gd` trenes

**world/**
- `ChunkManager.gd` carga por chunks y caché (`VERSION`, `CITY_PARTS`) · `WorldGenerator.gd` relieve y biomas
- `RoadNetworkGenerator.gd` carreteras y uniones · `RailwayNetworkGenerator.gd` vías · `HydrologyPlanner.gd` agua
- `SettlementDirector.gd` dónde hay poblaciones y qué barrios tienen
- `ProceduralArchitectAI.gd` plano de manzanas (`layout`, `GRAIN`) y edificios (`building`)
- `CityBlocks.gd` convierte el plano en geometría (`build_chunk`, `build_home`) · `ShopSigns.gd` rótulos (`ZONES`)
- `Building.gd`, `BuildingInteriorSystem.gd`, `InteriorFurniture.gd` interiores
- `BiomeEconomyPlanner.gd`, `PropFactory.gd`, `LotConnector.gd`, `CityLifeDecorator.gd`, `StreetKit.gd`, `FloraLibrary.gd`, `FloraBatch.gd`

**characters/** modelo modular, editor, materiales, ciclos de andar · **ui/** HUD, minimapa, documentos · **dev/** pruebas y capturas.

Modelos: `assets/models`. Generadores en `E:\LocalAI\scripts` (`sims_kit.py`, `sims_wear.py`, `hair_kit.py`, `officer_kit.py`,
`car_body.py`, `police_vehicle_kit.py`, `weapon_kit.py`, `make_material_textures.py`, entre otros; ver la cabecera de cada uno).

## 6. Probar

Pruebas sin ventana:

```powershell
E:\LocalAI\bin\godot.cmd --headless --path E:\LocalAI\proyectos\Juego_Emergencias_Pruebas res://scenes/Main.tscn -- --autostart --selftest
```

Cambiar `--selftest` por `--flowtest` (parada, multa, detención, accidente) o `--wheeltest` (ruedas y frenos).
Comprobar errores de compilación:

```powershell
E:\LocalAI\bin\godot.cmd --headless --path E:\LocalAI\proyectos\Juego_Emergencias_Pruebas --editor --quit
```

Capturas y FPS (con ventana): `-- --autostart cnp --shots out=<carpeta> --vis vis=fps gfx=0`.

Pruebas hechas a mano (tirones, atascos del personaje, tráfico): se escriben como `tests_*.gd` + `tests_*.tscn` en la raíz,
se lanzan con `-- --noauto` y **se borran al terminar**.

### Últimas medidas

| Prueba | Resultado |
|---|---|
| selftest (`seed=1003882772`) | Correcto (`entered=true`, 53,3 km/h, 5 avisos, SAMUR/061, parada y salida) |
| b1 (`seed=24385732`, `gfx=0`) | `puertas=85 peor_desnivel=0.00 m`, bordillos OK, campo→calzada 6/6, Portátil 308 fps (7,44 ms) |
| audit completo (`seed=799611810`, hasta ±60 km) | 493 glorietas / 1243 uniones: `desnivel_max=0.000 m`, `fallos_suelo=0`, `fallos_union=0`, `incoherentes=0`, `caídas=false` en los 4 ejes (±25 km) y ±60 km |
| FPS `--vis vis=fps gfx=0` (`seed=727705182`) | Inicio Portátil 227 fps (p99 9,1 ms) · Ciudad Portátil 57 fps (p99 32,2 ms) |

VRAM: 1,2–1,7 GB.

## 7. Pendiente y limitaciones conocidas

**Propuesto al usuario, sin respuesta:** que los coches circulen también por las calles interiores de los barrios.

**Limitaciones**
- La IA solo circula por avenidas y carreteras.
- Cada población mantiene cuatro avenidas en cruz desde la plaza.
- Los choques no abollan: ruido, parada e intermitentes.
- El ferrocarril es fijo (región inicial), sin desvíos y sin montar en tren.
- Los residentes de los interiores no reaccionan; una sola estancia por edificio.
- A decenas de km puede haber temblor de precisión.
- Con el trazado nuevo no se ha ejecutado todavía una prueba automática geométrica exhaustiva de colisión terraza↔bordillo en todas las semillas (verificada visualmente en capturas de calle `--vis` y máscara de `CityLifeDecorator.gd`).
- La vía ferroviaria fija `Cercanías C-1` (`lvl=5`) puede producir 1–2 cruces a nivel o solapes puntuales con alguna vía local según la semilla (`incoherentes=1` por `C-1` en `--b1 seed=24385732`, `solapes=16 m` en `Puerto Franca del Río` en `seed=799611810`); no se ha modificado el trazado ferroviario para no alterar `--selftest`/`--flowtest`.
- En pasos de montaña muy abruptos (`106 m` de desnivel en ~590 m), el tope de pendiente longitudinal sube hasta `0.18` (techo de seguridad `0.24`) para mantener `fallos_union=0` en glorietas.
- En `--b1` (`seed=24385732`) se observó `andar entrar en casas: 1 de 4` y `sin_acceso=3` (corresponden al alcance del Bloque 2).

**Esperan que el usuario los pida:** Salto 3D bloque 2 (vehículos) y bloque 3 (edificios y vegetación).

**Sonidos reales:** requieren descargar paquetes; pedir permiso antes.

**Interiores:** plan de ampliación en `PROMPT_FUTURO_INTERIORES.md`.

## 8. Trampas ya conocidas

- Si cambia la generación del mundo, subir `VERSION` en `ChunkManager.gd` (ahora 16).
- Caché del mundo en `user://world_cache/<semilla>_v<VERSION>`; puertas y fichas en `user://world_cache/<semilla>`.
  `user://` suele ser `%APPDATA%\Godot\app_userdata\Simulador Policial España`. La ruta `20260515_v4` de otros documentos está anticuada.
- Las colisiones de aceras necesitan `backface_collision = true` o el personaje se queda atascado.
- El vado de la comisaría (x 9–24 en `WorldBuilder._build_centre`) debe quedar libre o el patrulla choca al salir.
- Crear personajes en mitad de la partida da tirones: usar la reserva `driver_pool` (`TrafficAI.setup`).
- GDScript falla al inferir tipos desde valores sin tipo: declararlos (`var x: float = ...`).
- Al editar desde PowerShell 5.1, escribir en UTF-8 **sin BOM**.
- `PLAN_MAESTRO.md` de este proyecto está **dañado** (7557 bytes a cero). No se ha tocado. Hay archivos con ese nombre en
  `E:\LocalAI\proyectos\SIMULADOR` y `E:\LocalAI\proyectos\proyecto_20261215_200534`, sin comprobar que sean el mismo plan.

## 9. Copias de seguridad (`E:\LocalAI\backups`)

| Carpeta | Anterior a |
|---|---|
| `pre_bloque1` | primer bloque de expansión |
| `pre_personajes_aaa` | modelos de personaje nuevos |
| `pre_audio` | sistema de sonido |
| `pre_mundo_organico` | mundo orgánico |
| `pre_uniones` | arreglo de cruces y rotondas |
| `pre_trazado_modular` | manzanas modulares y conductores |

## 10. Bitácora Bloque 1 (Mundo infinito, relieve urbano, glorietas, aceras y mobiliario)

**Estado:** Cerrado y verificado (pendiente confirmación del usuario para iniciar Bloque 2). **Nota:** `PLAN_MAESTRO.md` en la raíz sigue dañado (7557 bytes a cero), por lo que esta bitácora vive aquí y en `docs/LEEME.md`.

### Scripts modificados (sin cambios en escenas `.tscn`)
- Semilla única por partida y streaming simétrico 4 ejes / relieve base: `scripts/systems/GameState.gd`, `scripts/systems/Main.gd`, `scripts/systems/WorldBuilder.gd`, `scripts/systems/SocialDirectorAI.gd`, `scripts/world/WorldGenerator.gd`, `scripts/world/BiomeEconomyPlanner.gd`, `scripts/world/SettlementDirector.gd` (roles aleatorios locales thread-safe, alivio suavizado `tanh` con cuestas reales y parques sin vaciado plano), `scripts/world/RailwayNetworkGenerator.gd`, `scripts/systems/TrainController.gd`, `scripts/systems/ZoneSystem.gd`, `scripts/world/ChunkManager.gd` (`VERSION := 16`, anticaída jugador+patrulla, race `_done.erase`), `scripts/world/FrustumStreamingManager.gd` (AABB vertical ampliada para colinas).
- Relieve urbano, cimientos, aceras continuas y máscara de mobiliario: `scripts/world/Building.gd` (`base_depth`), `scripts/world/ProceduralArchitectAI.gd` (`_plans_mutex`, `clear_cache`, `min_y` faldón, parques/huecos), `scripts/world/CityBlocks.gd` (`_poly_terrain` a 4 m, `_street_around` a 4 m y cotas `+0.045/+0.095` para evitar recortes de terreno en cuesta, pasos de peatones entre manzanas, parques/miradores y flora autóctona), `scripts/systems/SidewalkBuilder.gd` (anillo exterior y lazos interiores cerrados con chaflanes continuos sin invadir calzada ni el vado de comisaría), `scripts/world/CityLifeDecorator.gd` (máscara `walkable`/`pedestrian`/`obstacles` con margen de seguridad al bordillo).
- Glorietas niveladas, anclajes exactos, pendientes y herramientas de auditoría: `scripts/world/RoadNetworkGenerator.gd` (`_roundabout_at` cota media y terraplén, `_rb_anchor`/`_register_rb_arm`, `_rb_at_flat` para impedir pasos elevados sobre rotondas, `CORE` antes del suavizado/pendiente, curvas S en puertos de montaña y cálculo de `grade_lim` preservando `0.000 m` en glorietas, `_crosses_highway` en enlaces rurales/recintos), `scripts/dev/AuditTest.gd` (auditoría `_audit_roundabouts`, `_audit_urban_relief`, 4 ejes `±25 km` y `±60 km`, cámaras aéreas dentro de `view_distance`), `scripts/dev/VisualTest.gd` (altura de cámara `f2_acera` sobre `surface_height`).

### Fallos críticos solucionados
1. Semilla fija y dependencia del eje fijo `FIXED`: sustituido por `GameState.generate_world_seed()` (admite `--seed=<N>` opcional para regresión) y roles locales barajados por semilla (`role_cell()`), verificando semillas y mapas distintos en cada arranque (`661224192`, `24385732`, `736546139`, `956388843`, `799611810`, `1003882772`).
2. Rotondas flotantes o desconectadas (`desnivel 29,50 m` / `10,44 m`) y picos `pendiente_max=0.27`: corregida la interacción entre `MAX_GRADE` retroactivo y `CORE`, nivelada la glorieta con sus brazos (`fallos_suelo=0`) y garantizada la cota exacta en enlaces (`desnivel_max=0.000 m`, `fallos_union=0` sobre 493 glorietas y 1243 uniones en `seed=799611810`).
3. Terreno asomando por la calzada en pueblos/islas con relieve (`s_isla.png`) y aceras cortadas: malla urbana refinada de 7,5–8 m a 4 m con separación limpia calzada/bordillo/acera y aceras continuas alrededor de manzanas y esquinas.
4. Mesas/props en calzada y cruces de rurales por encima de autopistas: validación estricta en `CityLifeDecorator.gd` y penalización `_crosses_highway` al elegir conexiones rurales y enlaces.

### Cómo probar el Bloque 1
```powershell
# 1) Compilación sin errores
E:\LocalAI\bin\godot.cmd --headless --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" --editor --quit

# 2) Prueba funcional con semilla nueva automática
E:\LocalAI\bin\godot.cmd --headless --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp --selftest

# 3) Auditoría completa del mundo (glorietas, relieve urbano, ferry, streaming ±25 km en 4 ejes y ±60 km) + capturas
E:\LocalAI\bin\godot.cmd --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp --shots out=<carpeta> gfx=0 --audit

# 4) Batería Bloque 1 (puertas, bordillos, agua, presets Portátil/Medio/Alto/Ultra) y vistas calle/aceras
E:\LocalAI\bin\godot.cmd --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp --shots out=<carpeta> --b1 gfx=0
E:\LocalAI\bin\godot.cmd --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp --shots out=<carpeta> --streets gfx=0
E:\LocalAI\bin\godot.cmd --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp --shots out=<carpeta> --vis vis=calle,extra,fps gfx=0
```

## 11. Bitácora Auditoría Crítica — Bloque 1 (Calles sin cortes/manchas negras, rotondas/aceras y eventos viales)

**Estado:** Completado y verificado (pendiente confirmación del usuario para iniciar Bloque 2: vehículos 3D con gate de preview). **Nota:** `PLAN_MAESTRO.md` en la raíz sigue compuesto por 7557 bytes nulos, por lo que esta bitácora continúa en `docs/TRASPASO.md`.

### Scripts creados y modificados (sin cambios en escenas `.tscn`)
- Corrección de *Z-fighting*, normales invertidas (`NaN` en `PuddleSystem.gdshader`), remates finales y trazado urbano:
  - `scripts/systems/WorldBuilder.gd`: corregida la cinta `_ribbon()` (sin solape `b += d * 0.7`, laterales suavizados en esquinas, devanado horario `[a1, a2, b1, b1, a2, b2]` y UVs explícitas también en `_flat_poly()`).
  - `scripts/systems/SidewalkBuilder.gd`: filtrado de segmentos degenerados y producto vectorial nulo en `_quad()` + UVs explícitas.
  - `scripts/world/RoadNetworkGenerator.gd`: guardas anti-triángulo degenerado + devanado horario y UVs en `_quad()`; descartados tramos recortados `< 0.14 m`; ampliado `_patch()` para intersecciones cruzadas; bordillo biselado continuo e isletas en `_roundabout()`; soporte de `"culdesac"` y cierre automático de extremos abiertos en `_finalize_endpoints()` excluyendo inicios de `Avenida`, calles interiores/recintos (`site_end`) y zonas bajo agua/puentes.
  - `scripts/world/CityBlocks.gd`, `scripts/world/ProceduralArchitectAI.gd`, `scripts/world/CityLifeDecorator.gd`: refinado de paso y márgenes en `_poly_terrain` (`2.6 m`), `_street_around` (`~2.5 m`) y `gap_plate`, cotas coherentes (`+0.075/+0.082/+0.092/+0.145/+0.148` m) y cálculo de `axis_reach`/`outer_edge` sobre bloques + huecos.
  - `scripts/world/WorldGenerator.gd` y `scripts/world/ChunkManager.gd`: eliminado `domain_warp_enabled = true` de `_cont` y `_river2` (cuyo muestreo interno en `FastNoiseLite` de Godot 4.8 introducía saltos > 1 m en tramos de 50 cm sobre poblaciones costeras como *La Seca*) y sustituido por warp 2D suave explícito en `_cont_at()` y `_river2_at()` (`_cont_warp`, `_riv_warp`); subida de caché a `VERSION := 19`.
- Sistema dinámico de eventos viales/urbanos e integración con tráfico IA:
  - `scripts/systems/RoadEventDirector.gd` (nuevo): planificador determinista y constructor con *streaming* por distancia (`< 220 m` activa, `> 275 m` descarga, máximo 1 alta por tick de `0.28 s`), `MultiMeshInstance3D` (cristales y andamiajes), materiales/mallas compartidos, exclusión ferroviaria `_near_rail(pos, 26.0)` y humo solo `< 95 m`. Genera `accident` (2 coches siniestrados, cristales, conos, balizas V-16 intermitentes, herido + testigo interactivos con `[E]`), `roadworks` (vallas, conos, señalización, zanja, excavadora/apisonadora y operarios reflectantes), `unfinished_road` (barreras New Jersey bicolor y transición a grava) y `building_site` (grúa torre rotatoria, andamio tubular, malla verde de seguridad, pilares/forjado inacabados, vallado y operario).
  - `scripts/systems/Main.gd`, `scripts/systems/SmartTrafficDirectorAI.gd`, `scripts/systems/TrafficCar.gd`: inicialización en `Main.gd`; evitación de vías totalmente bloqueadas en enrutamiento y esquiva activa (frenado ante cortes totales, reducción de velocidad, intermitente y desplazamiento lateral `_dodge_t` en cortes parciales).
  - `scripts/dev/AuditTest.gd`: añadida `_audit_road_events()` (`extremos_sin_remate`, `culdesacs`, `eventos_viales` y capturas de eventos/cul-de-sacs).

### Resultados verificados tras la última edición
- `--editor --quit`: salida `0` sin errores de carga ni compilación.
- `--headless -- --autostart cnp --selftest` (`seed=506645664`): `uniones incoherentes: 0`, `cars=16`, conducción, 5 tipos de aviso + GPS, ambulancia SAMUR/061, alto (`stop state=2 speed=0.00`) y salida del vehículo sin errores.
- `--autostart cnp gfx=0 --streets` (`seed=656925979`): `uniones incoherentes: 0`, inspección visual sin franjas negras ni *Z-fighting*.
- `--autostart cnp gfx=0 --b1` (`seed=60646209`): `vias=183 uniones=267 incoherentes=0`, `puertas=85 peor_desnivel=0.00 m`, entrar en casas `4 de 4`, subir/bajar bordillo `OK`, campo a calzada `6 de 6`, presets `Portátil / Bajo 265 FPS` · `Medio 147 FPS` · `Alto 85 FPS` · `Ultra 57 FPS`.
- `--autostart cnp --seed=489788317 gfx=0 --audit`:
  - `red origen`: `vias=134 incoherentes=0 []`; `red final`: `vias=837 glorietas=469 incoherentes=0 []`.
  - `glorietas=469 uniones_comprobadas=1202 desnivel_max=0.000 m fallos_suelo=0 fallos_union=0`.
  - `extremos_sin_remate=0`, `eventos_viales={ "accident": 9, "roadworks": 19, "building_site": 8 }` (en la semilla/zona inicial; `unfinished_road` se activa en ramales/tramos con remate `culdesac` cuando existen), *streaming* 4 ejes `±25 km` y `±60 km` sin caídas (`patrulla a 0.15 m`, `caídas=false`) y capturas visuales limpias en *La Seca* (`a_ciudad.png`), *Valhermosa del Marqués* (`a_metro.png`), *Santa Lucía del Río* (`a_isla.png`) y eventos.

### Cómo probar el Bloque 1
```powershell
# Compilación, selftest headless, calles, batería Bloque 1 y auditoría completa
E:\LocalAI\bin\godot.cmd --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" --editor --quit
E:\LocalAI\bin\godot.cmd --headless --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp --selftest
E:\LocalAI\bin\godot.cmd --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp gfx=0 --shots out=<carpeta> --streets
E:\LocalAI\bin\godot.cmd --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp gfx=0 --shots out=<carpeta> --b1
E:\LocalAI\bin\godot.cmd --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp gfx=0 --shots out=<carpeta> --audit
```
*(Nota: crear `<carpeta>` previamente si se lanza `--b1` porque `Block1Test.gd` no invoca `make_dir_recursive_absolute`; en `--audit` sí se crea automáticamente.)*

---

## 12. Bitácora Bloque 1 Ampliado (Puertos en costa real, pueblos conectados y sistema de parkings)
- **Corrección crítica de deformación costera (`WorldGenerator.gd`):** Se eliminó `FastNoiseLite.domain_warp_enabled = true` de `_cont` y `_river2` tras comprobar que generaba dientes de sierra en pasos cortos causando agujas de arena atravesando paseos marítimos; sustituido por helpers continuos `_cont_at()` y `_river2_at()` (`_cont_warp`, `_riv_warp`).
- **Puertos y frente marítimo en costa real (`BiomeEconomyPlanner.gd`, `RailwayNetworkGenerator.gd`, `RoadNetworkGenerator.gd`):**
  - El escáner costero de `pick_sites()` exige mar abierto sostenido (`base_height(x, z+36) < -2.5` y `z+72 < -3.0`) evitando riachuelos interiores, separa zonas portuarias respecto a polígonos y fija muelles en cota marítima limpia (`y = maxf(SEA_LEVEL + 2.8, 0.7)`).
  - En `_layout()`, `puerto_deportivo`, `puerto_comercial`, `astillero` y `paseo` dejan despejado el corredor `-Z` hacia las glorietas y plazas de muelle con cul-de-sac, alineando `"Ramal del puerto"` al apartado oeste de contenedores sin colisiones.
  - `_roundabout_at()` respeta `hint_y` sin forzar elevaciones excesivas sobre muelles costeros.
- **Pueblos sin carreteras muertas (`RoadNetworkGenerator.gd`):**
  - Eliminado el `return` temprano en `_urban_roads()` para aldeas y pueblos: los núcleos de `SettlementDirector` reciben ronda perimetral y glorietas cardinales conectadas sin arcos colgantes hacia el océano.
  - En `pueblo_montana` y `pueblo_agricola`, los extremos principales terminan en plaza-glorieta de retorno y se enlazan mediante circunvalación (`_connect_village_through()`) rodeando iglesia y viviendas hasta la vía secundaria opuesta.
- **Sistema de Parkings Multi-Arquetipo Conectados (`ParkingDirector.gd`, `ChunkManager.gd`, `WorldGenerator.gd`, `CityBlocks.gd`, `WorldBuilder.gd`):**
  - Nuevo director `ParkingDirector.gd` (integrado en `ChunkManager` v22, `WorldBuilder`, `CityBlocks` y `WorldGenerator` con `flatten()` y `hole()`): genera parkings `open`, `closed` (vallado, barrera, garita y marquesinas), `multistorey` (múltiples forjados con rampas transitables e iluminación) y `underground` (recorte de terreno `hole()`, rampa descendente a `-3.8 m`, sótano de hormigón y quiosco de acceso), conectados siempre a la calzada adyacente mediante delantales asfálticos (`_build_apron`) y con plazas ocupadas por `MultiMeshInstance3D` + colisionadores.
- **Auditoría verificada (`AuditTest.gd` `--audit ports`):**
  - `--editor --quit`: 0 errores.
  - `--headless -- --autostart cnp --selftest` (`seed=844503420`): `uniones incoherentes: 0`, tráfico y avisos OK.
  - `--autostart cnp --seed=489788317 gfx=0 --audit ports`: `glorietas=76`, `uniones_comprobadas=230`, `desnivel_max=0.000 m`, `fallos_suelo=0`, `fallos_union=0`, `extremos_sin_remate=0`, `parkings=47` (`bad_links=0`, 49 tras regiones exteriores), `underground_hole_ray=true`, FPS 51-190, `caídas=false`.

---

## 13. Bitácora Bloque 2 (Vehículos AAA, nueva flota de emergencias, escala real y deformación por choques)

**Estado:** Completado y verificado visualmente (detenido en el **Gate de Preview Visual del Bloque 2**, esperando confirmación del usuario para iniciar el Bloque 3).

### Pipeline Blender 4.3.2 (`tools/blender/` + `assets/models/`)
- `tools/blender/tex_factory.py`: generación procedural RGBA en NumPy (banda de rodadura, discos de freno perforados, parrilla nido de abeja, aluminio damero, tapicería textil, matrículas españolas UE, dameros Battenberg reflectantes, relojes de cuadro, mapa MDT y monitor médico ECG) con empaquetado PNG embebido en `.glb`.
- `tools/blender/mat_factory.py`: catálogo PBR compatible con Godot (`MAT_Body`, `MAT_Door`, `MAT_Hood`, `MAT_Trunk`, `MAT_Stripe`, `MAT_Battenberg`, ópticas independientes `MAT_Headlight_L/R`, `MAT_DRL_L/R`, `MAT_Taillight_L/R`, `MAT_Indicator_L/R`, puente ELS `MAT_LED_Left/Center/Right`, neumático mate `MAT_Tire`/`MAT_TireSide` con `specular=0.10, roughness=0.94`, y cristales translúcidos `MAT_Glass`/`MAT_Windshield`/`MAT_Glass_Lamp`).
- `tools/blender/mesh_builder.py`: carrocerías esculpidas con cuadrícula, *EdgeSplit* por normales ponderadas, llantas multirradio + pinza/disco de freno, bisagras con acciones NLA cuaterniónicas separadas (`Open_*`/`Close_*`), ópticas Bi-LED, puentes Aero-LED e interiores detallados (asientos + volante alineado a manos `HA_L`/`HA_R` de `Sit_Driving`, cuadro, MDT y pedales).
- `tools/blender/vehicle_bodies.py` y `tools/blender/build_vehicles.py`: generados e importados 12 vehículos detallados (`Patrol_CNP.glb`, `Patrol_GC.glb`, `SUV_Seprona.glb`, `Ambulance_UVI.glb` con camilla, botellas O2 y monitor ECG; `Van_UIP.glb` con rejas/bancos; `Firetruck_BUP.glb` con persianas, manómetros y monitor de agua; `Moto_Police.glb` con motor bóxer, maletas y mástil ELS; `Civilian_Car.glb`, `Civilian_Compact.glb`, `Civilian_SUV.glb`, `Civilian_Van.glb`, `Civilian_Truck.glb`) + 4 LODs curvos aparcados (`Parked_0.glb..Parked_3.glb`, 604 tris c/u), verificando holguras de asiento contra `Char_Male.glb` (`verify_zero_clipping()` -> `all_ok=True`).

### Scripts y escenas Godot 4.8 modificados/creados
- `scripts/systems/VehicleDamageSystem.gd` (nuevo): duplicación perezosa de mallas al primer impacto, deformación física de vértices con protección de habitáculo (`MeshDataTool` + recálculo de normales), rotura física de parabrisas y lunas con partículas de cristal y SFX sintetizado, rotura independiente de faros (`FL/FR/RL/RR`, apagando su `SpotLight3D` asociada), descolgado y desprendimiento físico (`RigidBody3D`) de parachoques/capó, pérdida de potencia mecánica y humo de radiador con *culling* por distancia (`< 85 m`).
- `scripts/systems/VehicleSystems.gd`: soporte genérico `model_path` e `is_motorcycle`, calibración dinámica de `Seat_*`/`DoorAnchor_FL`, ruedas estabilizadoras gemelas e inclinación dinámica para moto policial, acoplamiento de `VehicleDamageSystem` + detección real por impulsos/deltas de velocidad, exclusión de faros rotos, ajuste de altura visual de ruedas/suspensión (`vw.position.y = radius + wheel_rest_length * 0.36`, offset visual `wn.position.y = 0.042`) para apoyar neumáticos sin hundimiento ni flotación sobre la calzada, y override mate en tiempo de ejecución para `MAT_Tire*`.
- `scripts/systems/ELSController.gd`: ajuste seguro de altura/energía del puente ELS de día (`omni_range = 8.5`).
- `scripts/systems/PlayerOfficer.gd`: acceso y salida dinámicos por anclajes reales (`door_far_local()`, `door_near_local()`, `door_sill_local()`), montaje directo sin abrir puertas en `Moto_Police`, y ajuste de cámara en 1.ª/3.ª persona según la altura del asiento en cabinas altas.
- `scripts/systems/TrafficCar.gd` y `scripts/systems/SmartTrafficDirectorAI.gd`: registro de 13 modelos (`CAR_MODELS`), 4 variantes civiles con conductor real (`ensure_driver()`), corrección del pivote de giro en ruedas (`steer.position = wheel.position`), integración de `VehicleDamageSystem` + `ELSController` para tráfico de emergencias y distribución por zona (`compact`, `sedan`, `suv`, `van`, `camion`, `autocaravana`, `tractor`).
- `scripts/systems/CalloutManager.gd` y `scripts/systems/RoadEventDirector.gd`: aplicación de daño real (`apply_wreck_damage()`) en vehículos siniestrados de accidentes y avisos.
- `scripts/world/StreetKit.gd` y `scripts/world/PropFactory.gd`: sustitución de cajas aparcadas por `Parked_0..3.glb` curvos (renderizado por `MultiMeshInstance3D` en una sola llamada de dibujo para aparcamientos de planta/subterráneos y variantes tintadas por instancia).
- `scenes/vehicles/`: creadas `Ambulance_UVI.tscn`, `Firetruck_BUP.tscn`, `Van_UIP.tscn`, `SUV_Seprona.tscn`, `Moto_Police.tscn`; actualizadas `Patrol_CNP.tscn` y `Patrol_GC.tscn` (`wheelbase = 2.94`).
- `scripts/dev/AuditTest.gd`: añadida batería `_audit_vehicles_b2()` (`--audit b2`) con capturas multiángulo de flota de emergencias, flota civil, piloto sentado + puertas/capó abiertos + compañero al lado, interior de cabina, motorista en moto, interior de ambulancia UVI, deformación por colisión y parking multi-planta.

### Resultados verificados tras la última edición
- `--editor --quit`: salida `0` sin errores de importación o scripts.
- `res://tools/test_vehicle.tscn`: salida `0`; 12 animaciones (`Open_*`/`Close_*`), 6 partes móviles, 4 ruedas en contacto (`REST y=0.027356`), `ACCEL speed=52.93 km/h`, `BRAKED speed=0.23`.
- `--headless -- --autostart cnp --selftest` (`seed=914441510`): salida `0`; `cars=16`, `entered=true human_driven=true`, `speed=54.3 km/h`, `siren=true`, 5 avisos + GPS, ambulancia en camino y `exited=true`.
- `-- --autostart cnp --seed=489788317 gfx=0 --shots out=...\shots_b2 --audit b2`: salida `0`; `B2_DAMAGE_AUDIT`: `engine_hp: 0.31`, `front_hp: 0.16`, `broken_lights.FL: true`, `broken_glass.Windshield: true`, `detached_parts: ["Bumper_F"]`, `smoke_active: true`, `lights_energy=[0.0, 3.2]`. Todas las capturas en `shots_b2/` revisadas visualmente sin obstrucciones, con botas y neumáticos apoyados sobre el asfalto y sin *clipping* en cabina ni moto.

### Cómo probar el Bloque 2
```powershell
# Recompilar GLBs en Blender (opcional)
E:\LocalAI\blender\blender.exe -b --python "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas\tools\blender\build_vehicles.py"

# Verificación de compilación, física vehículo, selftest y galería de capturas Bloque 2
E:\LocalAI\bin\godot.cmd --headless --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" --editor --quit
E:\LocalAI\bin\godot.cmd --headless --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" res://tools/test_vehicle.tscn
E:\LocalAI\bin\godot.cmd --headless --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp --selftest
E:\LocalAI\bin\godot.cmd --path "E:\LocalAI\proyectos\Juego_Emergencias_Pruebas" -- --autostart cnp --seed=489788317 gfx=0 --shots out="E:\LocalAI\proyectos\Juego_Emergencias_Pruebas\shots_b2" --audit b2
```


## 14. Bitácora Claude · Patrulla "hero" (2026-12-19)

- Piel de personajes: `scripts/characters/skin.gdshader` (más mate, relieve a dos escalas, falso subsurface en bordes, brillo graso solo en parches).
- Patrulla CNP/GC rehechos con un método nuevo: `tools/blender/patrol_aaa.py` (superficie paramétrica única de la que se recortan puertas, capó, portón, parachoques y parabrisas; huecos de rueda circulares con pozo y moldura; interior propio). Se activa con `aaa_hero: True` en `VEHICLE_SPECS` (`build_vehicles.py`); el resto de vehículos sigue con el generador antiguo.
- `ONLY=Patrol_CNP` limita `build_vehicles.py` a un vehículo. `tools/car_shots.tscn` (env `CARSCN`, `CARSHOTS`) hace capturas de cualquier escena de `scenes/vehicles/`.
- Copia previa: `E:\LocalAI\backups\pre_carroceria_patrulla`.
- Pendiente (móvil): ~24,7 k triángulos por patrulla; reducir ruedas (1,4 k c/u), rótulos (0,7 k c/u) y asientos con un LOD. Siguiente: aplicar el método al resto de la flota tras el visto bueno.

- (2026-12-19, cont.) Patrulla hero pulido: franja a altura constante, arcos de rueda con moldura que sigue la chapa, holguras de puertas 6 mm, capó con hombro redondeado, estribo solo entre ruedas, barra de luces LED, mampara, alerón con 3.ª luz. ~21,9 k tris. Error `material is null` en TrafficCar.gd:321 es del renderer dummy en headless (duplica MeshInstance3D fuera del árbol), no del modelo.

- (2026-12-19, Opus) Patrulla: faros/pilotos/rejillas/tomas como calcas a ras de chapa (	ools/blender/patrol_decals.py), tapas de morro/cola en rejilla plana con porton entre pilotos, anillos sin pliegues, barra LED con lente transparente, pilar B negro, molduras de cintura, POLICÍA trasero. ~22,9 k tris.
- (2026-12-19) Patrulla: pasos de rueda cortan también la fila inferior (sin aletas bajo la rueda), moldura de arco afinada, negros más realistas (pilares brillo, plásticos mate), asientos moldeados (_seat_loft) con vivos azules, banco trasero de plástico, volante toroidal (mesh_builder). ~23,8 k tris.
- (2026-12-19) Patrullas a medidas de SUV compacto real (4,45x1,84x1,655, batalla 2,68, rueda r0,355, capo largo con pilar A tras eje delantero, porton inclinado), aletas con volumen, moldura inferior negra tipo SUV, franja continua. Pendiente: hombro trasero junto al pilar C.
- (2026-12-19) Lateral: seccion mas volumetrica, cintura ascendente (cuña) con franja corregida, lunas con forma (pilar A inclinado, quiebro trasero, custodia trapezoidal) via mascaras negras + junquillo cromado. Backups: %TEMP%\patrol_aaa.bak*.py
- (2026-12-19) Zona acristalada lateral rehecha de cero (_skin en finish_hero): marcos de chapa siguiendo la carroceria, junta negra, lunas redondeadas hundidas 7 mm, quiebro trasero, custodia trapezoidal, pilar B negro. ~27,9 k tris.
- (2026-12-19) Sin barras de techo (barra LED con tacos y ganchos al marco), holguras 4 mm + fondo bajo capo, moldura de arco ceñida, arco +1,2 cm, luneta trasera rehecha (serigrafia negra, contorno redondeado), 3a luz de freno LED, interior nuevo (salpicadero lofted, cuadro, pantalla, aireadores, consola con selector/posavasos/reposabrazos, pedales, tapizados de puerta). ~30,7 k tris.
- (2026-12-19) Corregido socavon costado/hombro (ranura entre capo y aleta): x del hombro limitado al ultimo nervio. Moldura de cintura ahora en la base de la luna.
- (2026-12-19) Juntas de puertas cerradas (holgura 2 mm + jambas color carroceria), piel del invernadero suavizada y soldada al lateral (sin 'cuadro' en pilar C), ruedas -3 cm.
- (2026-12-19) VehicleSystems: rueda visual centrada en el eje fisico (antes +0.042). Quitada lamina delantera; suelo subido (no asoma bajo estribos/morro).
- (2026-12-19) Ruedas patrulla bajadas 9 cm (GLB wr-0.09); VehicleSystems usa min(radio, altura eje del modelo) para el anclaje de la rueda.
- (2026-12-19) Interior: volante con airbag y 3 radios reales, palancas, emisora, parasoles, retrovisor interior, asideros, cinturones en cinta; quitadas cajas viejas; materiales interiores en grises neutros.
- (2026-12-19) Pantallas (cuadro y central) con emision plana (las texturas vp_tex llegaban negras al GLB). Flota completa regenerada all_ok; test_vehicle y selftest OK.
