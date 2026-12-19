class_name WindRotor
extends Node3D
## Rotor de aerogenerador.


func _process(delta: float) -> void:
	rotation.z += delta * 0.9
