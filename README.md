# PANTEÓN: Mundo sin Guion

Juego multijugador asimétrico en **Godot 4** impulsado por la **API de Gemini**.

## Arquitectura del Proyecto

* `core/`
  * `WorldState.gd`: Fe, Miedo, Herejía, Maná divino, economía (valor del oro/pan) y Eras de 35 minutos.
  * `ContractManager.gd`: Plegarias, pactos divinos y detección de perjurio.
  * `AtomicActions.gd`: Ejecutor de las acciones JSON de Gemini (clima, entidades, zonas de efecto, objetos, estadísticas, eras).
* `network/`
  * `NetworkManager.gd`: Multijugador ENet (Host/Unirse, sincronización de jugadores, plegarias y respuestas de Gemini).
* `ai/`
  * `GeminiClient.gd`: Cliente HTTP hacia la API de Gemini (con modo simulación automático si no hay clave).
  * `PromptBuilder.gd`: System prompt con regla *Pata de Mono* y catálogo de acciones atómicas.
* `world/`
  * `WorldMap.gd`: Mapa 2D (2400x1600) con Plaza, Templo, Forja Libre, Mercado, Bosque, Río y **Zona Ciega (Velo de Hierro)**.
* `entities/`
  * `PlayerAvatar.gd`: Avatar controlable (`WASD` + `Espacio` dash), cámara, vida, inventario y ocultamiento en Zona Ciega.
  * `VillagerNPC.gd`: Aldeanos autónomos que rezan, trabajan, huyen o se rebelan según las emociones del mundo.
  * `WorldItem.gd`: Reliquias y objetos recogibles en el mapa.
  * `AreaEffectZone.gd`: Zonas activas de fuego, curación, veneno o hielo.
* `ui/`
  * `GameUI.gd`: HUD adaptado al rol, consola libre, plegarias, forja, discursos y crónicas.

---

## Reglas de Equipo (Cero Conflictos en Git)

* **Persona 1 (Mundo, Entidades y Red):** `world/`, `entities/`, `network/`
* **Persona 2 (Cerebro IA, Core y UI):** `ai/`, `core/`, `ui/`

> Eviten editar `project.godot` o `scenes/main/Main.tscn` al mismo tiempo sin avisarse antes.

### Flujo diario de Git
```bash
git checkout main
git pull origin main
git checkout -b feat/mi-tarea
# ... trabajar ...
git add .
git commit -m "Descripción del cambio"
git push origin feat/mi-tarea
```

---

## Configurar la API Key de Gemini (Privado, NO se sube a Git)
El archivo `secrets.cfg` está en `.gitignore` para que nunca se filtre tu clave.
1. Copia `secrets.example.cfg` a `secrets.cfg`.
2. Pon tu API key dentro de `secrets.cfg`:
   ```ini
   [gemini]
   api_key="TU_API_KEY_AQUI"
   model="gemini-2.5-flash"
   ```
*(También puedes usar la variable de entorno `GEMINI_API_KEY` en tu sistema).*
