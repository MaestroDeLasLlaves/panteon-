class_name UIKitCone
extends RefCounted
## Cono de tráfico decorativo (reutilizado por los avisos).


static func make() -> Node3D:
	return VehicleInteraction.make_item("cones")
