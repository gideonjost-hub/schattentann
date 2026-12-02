extends Node3D
## Welt-Behälter: Verweise auf Teilsysteme + Interaktionsliste (wie world.interactables in world.js).

var forest: Node3D
var grass: Node3D
var props: Node3D
## Interaktionen: {pos: Vector3, label: Callable -> String (leer = keine), use: Callable, r: float}
var interactables: Array = []

func add_interactable(pos: Vector3, label: Callable, use: Callable, r := 2.6) -> Dictionary:
	var it := {"pos": pos, "label": label, "use": use, "r": r}
	interactables.append(it)
	return it
