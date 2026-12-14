# PANTEÓN: Mundo sin Guion

Juego multijugador asimétrico en **Godot 4** impulsado por la **API de Gemini**.

## Reglas de Equipo (Cero Conflictos en Git)

### División de carpetas
* **Persona 1 (Mundo, Entidades y Red):**
  * `world/`
  * `entities/`
  * `network/`
* **Persona 2 (Cerebro IA, Core y UI):**
  * `ai/`
  * `core/`
  * `ui/`

> **Regla importante:** Eviten editar `project.godot` o `scenes/main/Main.tscn` los dos al mismo tiempo sin avisarse antes.

### Flujo diario de Git
1. Antes de empezar:
   ```bash
   git checkout main
   git pull origin main
   ```
2. Crea tu rama para tu tarea:
   ```bash
   git checkout -b feat/mi-tarea
   ```
3. Guarda y sube tus cambios:
   ```bash
   git add .
   git commit -m "Descripción corta del cambio"
   git push origin feat/mi-tarea
   ```
4. Hagan Merge / Pull Request en GitHub hacia `main`.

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
