class_name Powers
extends RefCounted
## Powers concretos del slice. strength/pudredumbre/thorns/regen.
## Convención de eventos: turn_started/turn_ended llevan {"who": Combatant}.

## Nombre jugable de cada estado. Vive AQUÍ y no en la UI porque el núcleo también
## enseña texto de reglas y llegó a escribir el id interno en inglés ("Thorns").
## `SymTheme.power_label()` lee de aquí para que no haya dos verdades.
## LA ESCALERA DE LA CARNE. Tres peldaños encadenados, y cada nombre dice lo que
## hace sin que haya que leer el texto de reglas:
##
##   PUDREDUMBRE  la carne se pudre → te muerde cada turno, y va a menos
##   GANGRENA     la carne muerta no vuelve → la Pudredumbre deja de menguar
##   LEPRA        la lepra contagia → la Pudredumbre CRECE y salta a los demás
##
## Ninguno de los dos últimos hace daño por su cuenta: lo que hacen es cambiarle las
## reglas al de abajo. Por eso subir de peldaño no es "más números", es otra cosa.
const LABEL := {
	"strength": "Fuerza",
	"pudredumbre": "Pudredumbre",
	"gangrena": "Gangrena",
	"lepra": "Lepra",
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


class Pudredumbre:
	extends Power
	## Al FIN del turno del dueño: pierde HP = stacks (ignora block).
	##
	## Y después mengua… salvo que le hayan cambiado las reglas desde arriba. Este es
	## el único sitio del juego donde un estado consulta a otro, y es a propósito: la
	## escalera de la carne se lee aquí entera y no repartida en tres ficheros.

	func _init() -> void:
		id = "pudredumbre"

	func _on_attach() -> void:
		_listen("turn_ended", _on_turn_ended)

	func _on_turn_ended(p: Dictionary) -> void:
		if p.get("who") != owner or stacks <= 0:
			return
		engine.queue.enqueue(Actions.lose_hp(null, owner, stacks))
		if owner.power_stacks("lepra") > 0:
			stacks += 1     # la lepra avanza: cada turno se pudre MÁS
		elif owner.power_stacks("gangrena") > 0:
			pass            # la carne muerta no vuelve: se queda clavada
		else:
			stacks -= 1
		if stacks <= 0:
			owner.remove_power(self)


class Gangrena:
	extends Power
	## LA CARNE MUERTA NO VUELVE. No hace daño por sí misma: lo que hace es que la
	## Pudredumbre deje de menguar, así que lo que te metieron se queda mordiendo
	## hasta el final del combate.
	##
	## No decae nunca — una vez gangrenado, gangrenado. Es lo que la hace un peldaño
	## y no un truco de un turno.

	func _init() -> void:
		id = "gangrena"


class Lepra:
	extends Power
	## EL ÚLTIMO PELDAÑO. Dos cosas, las dos evidentes por el nombre:
	##
	##   avanza    la Pudredumbre del leproso CRECE en vez de menguar
	##   contagia  al acabar el turno salta 1 de Pudredumbre a todo lo demás que siga
	##             vivo en la mesa
	##
	## **La lepra no elige bando.** Contagia a los demás enemigos y también a ti: si
	## la sueltas, estás en la misma habitación. Ese es el precio de haber llegado
	## arriba del todo, y es lo que la convierte en una decisión y no en un botón.

	func _init() -> void:
		id = "lepra"

	func _on_attach() -> void:
		_listen("turn_ended", _on_turn_ended)

	func _on_turn_ended(p: Dictionary) -> void:
		if p.get("who") != owner or stacks <= 0:
			return
		for otro in _mesa():
			if otro == owner or not otro.is_alive():
				continue
			engine.queue.enqueue(Actions.apply_power(owner, otro, "pudredumbre", 1))

	## Todo lo que respira en el combate. Duck-typing, igual que el resto del motor:
	## los tests montan engines pelados y no siempre traen jugador o enemigos.
	func _mesa() -> Array:
		var out: Array = []
		if engine == null:
			return out
		if engine.get("player") != null:
			out.append(engine.player)
		for e in (engine.get("enemies") if engine.get("enemies") != null else []):
			out.append(e)
		return out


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
		"pudredumbre":
			return Pudredumbre.new()
		"gangrena":
			return Gangrena.new()
		"lepra":
			return Lepra.new()
		"thorns":
			return Thorns.new()
		"regen":
			return Regen.new()
	assert(false, "power desconocido: " + power_id)
	return null
