class_name Powers
extends RefCounted
## Powers concretos del slice. strength/venom/thorns/regen.
## Convención de eventos: turn_started/turn_ended llevan {"who": Combatant}.

## Nombre jugable de cada estado. Vive AQUÍ y no en la UI porque el núcleo también
## genera texto de reglas: `Amalgam._describe` escribe el texto de una carta que
## acaba de nacer, y estaba enseñando el id interno en inglés ("Thorns").
## `SymTheme.power_label()` lee de aquí para que no haya dos verdades.
const LABEL := {
	"strength": "Fuerza",
	"venom": "Veneno",
	"thorns": "Espinas",
	"regen": "Regeneración",
}


static func label_of(power_id: String) -> String:
	return LABEL.get(power_id, power_id.capitalize())


class Strength:
	extends Power
	## Pasivo: el engine suma stacks al crear acciones de ataque del dueño.

	func _init() -> void:
		id = "strength"


class Venom:
	extends Power
	## Al FIN del turno del dueño: pierde HP = stacks (ignora block), decae 1.

	func _init() -> void:
		id = "venom"

	func _on_attach() -> void:
		_listen("turn_ended", _on_turn_ended)

	func _on_turn_ended(p: Dictionary) -> void:
		if p.get("who") != owner or stacks <= 0:
			return
		engine.queue.enqueue(Actions.lose_hp(null, owner, stacks))
		stacks -= 1
		if stacks <= 0:
			owner.remove_power(self)


class Thorns:
	extends Power
	## Reacciona SOLO a ataques (is_attack) que dañen al dueño: encola daño al
	## atacante. El contraataque NO es ataque → dos Espinas no rebotan infinito.

	func _init() -> void:
		id = "thorns"

	func _on_attach() -> void:
		_listen("damage_dealt", _on_damage_dealt)

	func _on_damage_dealt(p: Dictionary) -> void:
		if p.get("target") != owner or not p.get("is_attack", false):
			return
		var attacker = p.get("source")
		if attacker == null or not attacker.is_alive():
			return
		engine.queue.enqueue(Actions.damage(owner, attacker, stacks))


class Regen:
	extends Power
	## Al INICIO del turno del dueño: cura stacks, decae 1.

	func _init() -> void:
		id = "regen"

	func _on_attach() -> void:
		_listen("turn_started", _on_turn_started)

	func _on_turn_started(p: Dictionary) -> void:
		if p.get("who") != owner or stacks <= 0:
			return
		engine.queue.enqueue(Actions.heal(owner, stacks))
		stacks -= 1
		if stacks <= 0:
			owner.remove_power(self)


static func make(power_id: String) -> Power:
	match power_id:
		"strength":
			return Strength.new()
		"venom":
			return Venom.new()
		"thorns":
			return Thorns.new()
		"regen":
			return Regen.new()
	assert(false, "power desconocido: " + power_id)
	return null
