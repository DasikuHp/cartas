class_name Seals
extends RefCounted
## SELLOS — el motor de combos.
##
## Se pegan a una carta, cambian lo que HACE, y sobreviven a cualquier fusión:
## la carta nacida hereda los sellos de sus dos padres. Ahí está la profundidad
## combinatoria — pocos sellos por muchas cartas dan muchas combinaciones sin
## tener que autorar cada una.
##
## Regla de diseño, y es dura: **ningún sello es un porcentaje**. Cada uno hace
## algo DISTINTO que el jugador pueda aprender, anticipar y buscar. Un sello que
## solo sube un número no genera decisiones, genera cifras.
##
## Combinan entre sí a propósito:
##   mortaja + ceniza   golpe escalado con tu bloqueo, y encima duplicado
##   grieta  + enjambre veneno aplicado dos veces
##   hambre  + coro     motor que crece solo y se paga a sí mismo

const DATA := {
	"sanguijuela": {
		"name": "Sello de la Sanguijuela",
		"text": "Al infligir daño, te curas la mitad.",
	},
	"enjambre": {
		"name": "Sello del Enjambre",
		"text": "Se juega dos veces. Cuesta 1 más.",
	},
	"ceniza": {
		"name": "Sello de Ceniza",
		"text": "Su efecto se duplica, pero se consume al jugarla.",
	},
	"coro": {
		"name": "Sello del Coro",
		"text": "Después de jugarla, la siguiente carta cuesta 0.",
	},
	"mortaja": {
		"name": "Sello de la Mortaja",
		"text": "Gana daño igual al bloqueo que tengas ahora.",
	},
	"hambre": {
		"name": "Sello del Hambre",
		"text": "Gana +1 permanente cada vez que la juegas.",
	},
	"grieta": {
		"name": "Sello de la Grieta",
		"text": "Aplica Pudredumbre igual al daño que inflige.",
	},
}


static func all_ids() -> Array:
	return DATA.keys()


static func name_of(id: String) -> String:
	return DATA.get(id, {}).get("name", id)


static func text_of(id: String) -> String:
	return DATA.get(id, {}).get("text", "")


## Texto de todos los sellos de una carta, para que la UI pueda explicarlos.
static func describe(ci: CardInstance) -> String:
	var out: Array = []
	for s in ci.seals:
		out.append("%s: %s" % [name_of(s), text_of(s)])
	return "\n".join(out)


static func has(ci: CardInstance, id: String) -> bool:
	return ci.seals.has(id)


## El Enjambre encarece; ningún otro sello toca el coste.
static func cost_of(ci: CardInstance, base: int) -> int:
	return base + 1 if has(ci, "enjambre") else base


## Cuántas veces se resuelve la carta.
static func repeats(ci: CardInstance) -> int:
	return 2 if has(ci, "enjambre") else 1


## La Ceniza obliga a consumir.
static func forces_exhaust(ci: CardInstance) -> bool:
	return has(ci, "ceniza")


## Transforma los efectos ANTES de encolarlos. Es el único punto donde los
## sellos tocan números, y cada uno lo hace por una razón distinta.
static func transform(ci: CardInstance, effects: Array, player) -> Array:
	var out: Array = []
	for e in effects:
		var c: Dictionary = (e as Dictionary).duplicate(true)
		var op: String = c.get("op", "")

		# Mortaja: el bloqueo que tienes AHORA se convierte en filo.
		if op == "damage" and has(ci, "mortaja") and player != null:
			c["amount"] = int(c.get("amount", 0)) + player.block

		# Hambre: cuantas más veces la has jugado, más pesa. `times_played` ya se
		# incrementó al jugar, así que la primera vez suma 1.
		if has(ci, "hambre") and op in ["damage", "block", "heal"]:
			c["amount"] = int(c.get("amount", 0)) + ci.times_played

		# Ceniza: duplica todo lo que sea magnitud. Robo y energía NO se duplican
		# — multiplicar cartas rompe el balance mucho antes que multiplicar daño.
		if has(ci, "ceniza"):
			if op in ["damage", "block", "heal"] and c.has("amount"):
				c["amount"] = int(c["amount"]) * 2
			elif op == "apply_power" and c.has("stacks"):
				c["stacks"] = int(c["stacks"]) * 2

		out.append(c)

		# Grieta: el daño deja herida abierta. Se añade DESPUÉS del daño para que
		# el veneno use el importe ya transformado por los demás sellos.
		if op == "damage" and has(ci, "grieta"):
			out.append({
				"op": "apply_power", "power": "pudredumbre",
				"stacks": maxi(1, int(c.get("amount", 0))),
				"target": c.get("target", "enemy"),
			})

		# Sanguijuela: te alimentas de lo que arrancas.
		if op == "damage" and has(ci, "sanguijuela"):
			out.append({"op": "heal", "amount": maxi(1, int(c.get("amount", 0)) / 2)})
	return out


## Sellos que hereda una carta nacida de una fusión: los de AMBOS padres, sin
## repetir. Es la promesa central — un sello es para siempre.
static func inherit(a: CardInstance, b: CardInstance) -> Array:
	var out: Array = []
	for s in a.seals:
		if not out.has(s):
			out.append(s)
	for s in b.seals:
		if not out.has(s):
			out.append(s)
	return out
