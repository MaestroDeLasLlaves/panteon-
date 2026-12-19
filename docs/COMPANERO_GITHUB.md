# Guía para la IA del compañero: proyecto de policía (sustituye al anterior)

## Qué ha pasado
El proyecto antiguo del repositorio (`panteon-`, juego 2D de samuráis/ninjas) se **sustituye** por este proyecto Godot 4.8 de emergencias/policía en 3D (patrullas Patrol_CNP y Patrol_GC, flota de vehículos GLB, interiores, físicas de coche).

- Remoto: `https://github.com/MaestroDeLasLlaves/panteon-.git`
- Rama con la versión nueva: **`feat/policia`** (parte de `main`, que queda intacta).
- Rama `feat/mi-parte`: contiene el proyecto antiguo con los últimos cambios del autor; no se ha tocado.
- Autor: `arruguete07`.

## Pasos para tu IA
1. `git fetch origin`
2. `git checkout feat/policia` (para trabajar con la versión nueva).
3. Abrir la carpeta en **Godot 4.8**. La primera vez reimporta los assets (tarda); o `godot --headless --path . --editor --quit`.
4. Ejecutar `scenes/Main.tscn`. Si algo falla al cargar, mirar `docs/TRASPASO.md` (registro de cambios).
5. Para trabajar: crear una rama propia desde `feat/policia`, no commitear directo en ella.
6. Cuando el dueño del repo lo apruebe, `feat/policia` se fusiona en `main` (Pull Request en GitHub, o fusión directa si se acuerda).

## Contenido relevante
| Ruta | Qué es |
|---|---|
| `assets/models/*.glb` | Vehículos y personajes (Patrol_CNP/GC ~32 400 triángulos). |
| `tools/blender/*.py` | Generadores en Blender 4.3 (`build_vehicles.py` es la entrada). |
| `scripts/systems/VehicleSystems.gd` | Físicas del vehículo (rueda anclada a la altura del modelo). |
| `docs/TRASPASO.md` | Registro cronológico. |

## Reglas
- No subir `secrets.cfg` ni credenciales (está en `.gitignore`).
- No usar `git push --force` sobre `main`.
- La autenticación de GitHub la hace el usuario en el navegador; la IA no pide ni escribe contraseñas.

## Regenerar los modelos (opcional, requiere Blender 4.3)
```powershell
$env:ONLY="Patrol_"; & "C:\Program Files\Blender Foundation\Blender 4.3\blender.exe" -b --python "tools\blender\build_vehicles.py"
```