# Ampliar interiores, naves y habitaciones

Copia la sección «Prompt» en una sesión nueva. El resto explica cómo está montado hoy.

## Cómo funciona ahora

| Archivo | Qué hace |
|---|---|
| `scripts/world/BiomeEconomyPlanner.gd` | Coloca los recintos. Los objetos `house` y `nave` son edificios en los que se puede entrar. |
| `scripts/world/Building.gd` | Carcasa hueca: muros, puerta con bisagra, ventanas correderas y rompibles, cubierta. |
| `scripts/world/BuildingInteriorSystem.gd` | Carga y descarga interiores, controla `E` y guarda el estado por `building_id`. |
| `scripts/world/InteriorFurniture.gd` | Biblioteca de muebles: `_home()` para viviendas y `_warehouse()` para naves. |

- **Identificador**: `<recinto>:<índice>`, por ejemplo `pueblo_agricola_10:4`. Es estable entre partidas.
- **Semilla**: `hash(id)`. La misma semilla genera siempre el mismo interior.
- **Carga**: al abrir o romper una puerta o ventana. Descarga al cerrar todo y alejarse, o a más de 70 m.
- **Persistencia**: `user://world_cache/20260515_v4/interiors.json` (puerta abierta, cerradura forzada, ventanas, armario registrado).
- **Ejes**: la fachada principal mira a +Z local y el suelo del interior está en y = 0 del nodo `Interior`.

Si cambias la colocación de recintos o su orden, los `id` cambian y el estado guardado deja de coincidir.
Sube `ChunkManager.VERSION` cuando cambie la generación.

## Limitaciones actuales

- Una sola estancia por edificio, sin tabiques ni segunda planta transitable.
- Los residentes están quietos: no reaccionan a la entrada ni se guarda su estado.
- Los bloques grandes (`block`, `church`) y los edificios de la ciudad inicial son macizos.
- El mobiliario está hecho con primitivas; no hay modelos de Blender.

## Prompt

> Proyecto Godot 4.8 en `E:\LocalAI\proyectos\Juego_Emergencias_Pruebas`. Lee
> `PROMPT_FUTURO_INTERIORES.md` y los archivos `scripts/world/Building*.gd` e `InteriorFurniture.gd`.
> Amplía el sistema de interiores sin romper la semilla ni la persistencia existentes:
>
> 1. **Plantillas de habitaciones**: divide la planta en salón, cocina, dormitorio y baño con
>    tabiques y puertas interiores; segunda planta con escalera transitable (el jugador sube
>    escalones de hasta 0,35 m).
> 2. **Muebles en Blender** (`bpy`, exportados a `assets/models/interior/*.glb`): cama, sofá,
>    cocina, baño, mesas, sillas, estanterías. Materiales PBR con `MaterialLibrary`.
> 3. **Naves portuarias**: estanterías altas, contenedores abiertos, oficina acristalada,
>    carretillas y mercancía que se pueda registrar (contrabando según semilla).
> 4. **Comisaría y cuartel propios**: recepción, calabozos, armero, sala 091/062.
> 5. **Hospital, gasolinera y bar**: interiores específicos según el tipo de recinto.
> 6. **Residentes**: reaccionan a la entrada policial (saludan, huyen, se entregan) y su estado
>    se guarda junto al edificio.
> 7. **Avisos en interiores**: robo en vivienda, violencia doméstica o registro con orden judicial
>    que usen `CalloutManager`.
