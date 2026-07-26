class_name GameAction
extends RefCounted
## Base de toda acción de combate. Duck-typing deliberado en source/target/engine:
## la lógica es pura y los tests inyectan dobles.

var source = null       # Combatant (o null: efectos de entorno)
var target = null       # Combatant (o null: acciones sin objetivo, p.ej. robar)
var kind: String = "action"


## R3: toda acción re-valida su objetivo en el momento de resolverse.
func is_valid(_engine) -> bool:
	return target == null or target.is_alive()


func resolve(_engine) -> void:
	pass
