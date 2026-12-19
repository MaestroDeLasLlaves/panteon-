# Simulador Policial España (Juego_Emergencias_Pruebas)

Godot 4.x (probado con 4.8). Abrir la carpeta como proyecto o ejecutar:

    E:\LocalAI\bin\godot.cmd --path E:\LocalAI\proyectos\Juego_Emergencias_Pruebas

## Controles
WASD mover · Shift correr · Ratón mirar · V 1ª/3ª persona · E puerta/capó/maletero · F entrar/salir ·
Q modo ELS (0-3) · R tono sirena · X bocina · L faros · Espacio freno de mano · G conos/V-16 · T recoger ·
C chaleco · Tab MDT · Retroceso cerrar documentos · Esc liberar ratón.

## Parada de tráfico
Ponte detrás de un coche con ELS en modo 2 o 3 y espera el bloqueo; el vehículo se detiene en el arcén.
Acércate a la ventanilla (E) y usa el menú: DNI, permiso, circulación/ITV, seguro, alcoholemia, drogas,
bajar, cachear, maletero, multar, detener. Los detenidos se entregan en la comisaría/cuartel.

## Modo prueba sin interfaz
    godot --headless --path . res://scenes/Main.tscn -- --autostart --selftest
    godot --headless --path . res://scenes/Main.tscn -- --autostart --flowtest

## Controles nuevos a pie

| Tecla | Acción |
|---|---|
| Espacio | Saltar |
| Ctrl | Agacharse / levantarse |
| 1-5 / H | Desenfundar / enfundar |
| Botón derecho | Apuntar |
| R (con arma de fuego) | Recargar |
| B (sin arma) | Saludo |
| N (sin arma) | Dar el alto |
| C | Chaleco reflectante |
| V | Primera / tercera persona |

## Personaje
F2 (o el botón del menú) abre el editor: sexo, estatura, complexión y zonas del cuerpo, cara, pelo,
barba, marcas y ropa (uniforme, paisano, baño). Se guarda en `user://character_profile.json`.
- Modelos sobre las bases **realistas** CC0; se regeneran con `blender -b --factory-startup -P E:\LocalAI\scripts\sims_wear.py -- all` (`sims_kit.py` cuerpo, cara y piel; `hair_kit.py` mechones).
- Pelo, cejas y barba son tarjetas con `hair.gdshader`; los ojos usan `eye.gdshader`.
- Perfiles antiguos: `Bust` y `Glutes` se leen como `Chest_Size` y `Glutes_Size`.
- Copia de los modelos anteriores: `E:\LocalAI\backups\pre_personajes_aaa`.

## Mundo
Mapa de 4 x 4 km por chunks de 128 m: ciudad central, costa con puertos, montaña con presa, llanura y
desierto, con 24 recintos unidos por carreteras, rotondas y puentes.
La caché está en `user://world_cache/<semilla>_v<VERSION>/` (ahora `v16`); se puede borrar (también se pierde el estado de
puertas y ventanas).

## Edificios
En las casas y naves de los recintos: E abre o cierra puertas y ventanas, y registra el armario.
Con la defensa en la mano: E rompe un cristal o fuerza una puerta cerrada.
Cómo ampliarlos: `PROMPT_FUTURO_INTERIORES.md`.

## Capturas automáticas
    godot --path . res://scenes/Main.tscn -- --autostart cnp --shots out=<carpeta> <modo>
Modos: `--chars` (editor y agua), `--world` (recintos e interior), `--drive` (carreteras), `--swimfp`, `--fp`.

## Mundo infinito y poblaciones
- El mundo no tiene borde. La zona diseñada (ciudad de San Lorenzo) se funde con relieve continental: mar, islas, ríos y sierras.
- Al este hay un pueblo (~2 km) y la metrópolis (~4 km); al oeste, una ciudad (~2 km).
- Ferry: en el Puerto Deportivo pulsa **E** para ir a la isla remota; vuelve desde su muelle.
- Al entrar en una zona sale su ficha; también está en el MDT (**Tab** → Zona · Ficha). Todas se guardan en `user://world_cache/<semilla>/fichas.json`.
- Lejos de la ciudad inicial, los avisos salen cerca de ti y según los delitos del barrio.
- Con coordenadas de decenas de kilómetros puede aparecer temblor de precisión.

## Clima y calidad
- **F3** cambia el preset gráfico (Portátil/Bajo, Medio, Alto, Ultra). **F4** cambia el tiempo.

## Auditoría automática
`-- --autostart cnp --shots out=<carpeta> --audit` revisa cruces, solapes, pendientes, caídas y FPS, y guarda capturas.
## Créditos
El cuerpo base de los personajes parte de *Human Base Meshes* de Blender Studio (licencia CC0).
Las texturas de materiales se generan con `E:\LocalAI\scripts\make_material_textures.py`.

## Vida en la calle
- Peatones con identidad propia (nombre, DNI, oficio, antecedentes y carácter). Acércate y pulsa **E** para identificarlos.
- De vez en cuando surgen reyertas y hurtos cerca; se resuelven acudiendo.
- Armas: clic izquierdo dispara, botón derecho apunta, **R** recarga. Encañonar a alguien hace que levante las manos; disparar sin motivo resta puntos.

## Evolución visual
- **Charcos**: se llenan con lluvia y se secan poco a poco. Distintos en asfalto, acera, adoquín (solo en las juntas) y barro.
- **Agua**: olas, transparencia, reflejos, espuma en orillas y cáusticas.
- **Iluminación**: tonemap ACES, brillo suave y sonda de reflejos; SDFGI en Alto y Ultra, SSIL solo en Ultra (`VisualOverhaul.gd`).
- **Ciudades generadas**: avenidas radiales, anillos curvos, plazas y manzanas irregulares; ventanas con margen en las esquinas. La ciudad inicial conserva su trazado y usa las fachadas nuevas.
- **Bloques practicables**: en algunos barrios, portales con escalera y un piso por planta (el ascensor es decorativo).
- Si tocas `Building.gd`: las piezas fijas se funden en una malla por material (`_bake`) para ahorrar dibujos.

## Más pruebas
`--vida` prueba peatones y armas. `--vis vis=<grupo>` saca capturas y mide: `charcos`, `agua`, `ciudad`, `calle`, `extra`, `fps`, `coste` (un grupo cada vez; `gfx=0..3` fija el preset).

## Tráfico (`SmartTrafficDirectorAI.gd`)
- Reparte coches por las carreteras cercanas según tipo de vía, zona y hora. El reloj sale en el HUD; 1 hora de juego = 90 s. El cielo no cambia con la hora.
- Vehículos por zona: tractor (campo), autocaravana (costa), furgón (puerto/polígono). Son el coche base con piezas añadidas.
- Infractores (~10 %, más con criminalidad): veloz, salta semáforos, ebrio, temerario. A menos de 60 m se avisa con la matrícula y el motivo se recuerda al pararlo.

## Ferrocarril (`RailwayNetworkGenerator.gd`, `TrainController.gd`)
- Cercanías C-1 entre las dos ciudades y San Lorenzo (el apeadero del pueblo está sin servicio), ramal de mercancías al puerto y tranvía en la metrópolis.
- Pasos a nivel con barreras y luces; los coches de IA se detienen.
- Limitaciones: la red es fija (región inicial), sin desvíos entre líneas, el jugador no puede montar en los trenes y los viajeros solo se animan al subir y bajar.
- Al cambiar el trazado hay que subir `VERSION` en `ChunkManager.gd`.

## Calles, locales y sonido
- **Uniones**: la ciudad inicial tiene un solo anillo y una salida recta por lado; los cruces se construyen a partir de las calzadas que llegan, con esquinas en curva. Solo las glorietas urbanas llevan pasos de peatones.
- **Portales**: cada fachada que mira a la calle tiene puerta; en el centro los barrios van pavimentados de acera a acera.
- **Calles peatonales**: casco antiguo y parte del centro, con adoquín, bolardos, bancos y árboles. Esquinas de manzana vivas, achaflanadas o redondeadas.
- **Comercios** (`ShopSigns.gd`): el barrio decide qué negocios caben; algunos locales están cerrados (se alquila, se vende, se traspasa). Para añadir uno, ponlo en `ZONES` (máximo 64 rótulos).
- **Sonido** (`AudioBank.gd`): si hay archivos en `assets/audio` (`footstep_concrete_000..004`, `footstep_grass_000..004`, `engine`, `siren_hilo`, `siren_wail`, `siren_yelp`, en .ogg o .wav) se usan; si no, se sintetizan.
## Trazado modular y conductores
- **Manzanas** (`ProceduralArchitectAI.layout`): cada población se parte en cuadrantes, franjas y manzanas de largos distintos según el barrio (`GRAIN`), con cortes sesgados, deformación suave y contorno irregular. El centro inicial usa el mismo sistema (`WorldBuilder._build_centre`).
- **Conductores** (`TrafficCar.gd`): sin conductor el coche no avanza; rodean lo que está parado, dan volantazos ante el patrulla y los agresivos corren, se despistan y a veces chocan. Se reutilizan de una reserva creada en `TrafficAI.setup`.