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
## Y LA ESCALERA DEL ORO (mazo 2), espejo exacto pero sobre EL JUGADOR — el
## leproso pudre al rival, el burgués se hipoteca a sí mismo:
##
##   DEUDA    el interés compuesto → te muerde cada turno, y va a MÁS
##   MORA     el moroso no elige   → la Deuda deja de poder pagarse
##   EMBARGO  te quitan lo tuyo    → al acabar el combate pierdes cartas del MAZO
const LABEL := {
	"strength": "Fuerza",
	"pudredumbre": "Pudredumbre",
	"gangrena": "Gangrena",
	"lepra": "Lepra",
	"thorns": "Espinas",
	"regen": "Regeneración",
	"deuda": "Deuda",
	"mora": "Mora",
	"embargo": "Embargo",
	"hipoteca": "Hipoteca",
	"quemadura": "Quemadura",
	"enredo": "Enredo",
	# LOS CANDADOS (28 jul). No hacen daño: te quitan OPCIONES, que en un juego de
	# cartas duele más. Los ponen los enemigos, nunca tus cartas, y todos decaen
	# al empezar tu turno — son un aprieto de dos o tres turnos, no una condena.
	"sello_ataque": "Fauces cosidas",
	"sello_guardia": "Caparazón roto",
	"cerrojo": "Cerrojo",
	# LA ORDALÍA. La única mecánica del juego que no se resuelve con cartas: al
	# empezar tu turno tienes que superar una prueba de pulso o el turno se
	# pierde entero. La ponen los élites y el jefe — son ellos los que pueden
	# exigirte algo más que buenas decisiones.
	"ordalia": "Ordalía",
}

## Cuántas cartas te deja jugar el Cerrojo por turno. Tres es la mitad larga de
## una mano de cinco: aprieta de verdad sin dejarte mirando el turno pasar.
const CERROJO_LIMIT := 3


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


class Deuda:
	extends Power
	## Espejo de la Pudredumbre con el signo cambiado: al FIN del turno del dueño
	## muerde HP = stacks (ignora block, como el veneno)… y después CRECE 1. El
	## interés compuesto no mengua solo: se PAGA (op pay_debt) o se arrastra, y el
	## castigo real es procrastinar el pago. Sin tope a propósito.

	func _init() -> void:
		id = "deuda"

	func _on_attach() -> void:
		_listen("turn_ended", _on_turn_ended)

	func _on_turn_ended(p: Dictionary) -> void:
		if p.get("who") != owner or stacks <= 0:
			return
		engine.queue.enqueue(Actions.lose_hp(null, owner, stacks))
		stacks += 1


class Hipoteca:
	extends Power
	## LA DEUDA, CAMBIADA DE DUEÑO. Es la misma bestia que la Deuda —muerde al fin
	## del turno de quien la lleva, ignora bloqueo y crece sola— sólo que ahora la
	## lleva el bicho. Ese es todo el truco del burgués: no se quita el lastre, se
	## lo cuelga a otro.
	##
	## Crece 1 igual que la Deuda: si el combate se alarga, la hipoteca lo mata
	## sola. Por eso vale la pena acumular antes de traspasar.

	func _init() -> void:
		id = "hipoteca"

	func _on_attach() -> void:
		_listen("turn_ended", _on_turn_ended)

	func _on_turn_ended(p: Dictionary) -> void:
		if p.get("who") != owner or stacks <= 0:
			return
		engine.queue.enqueue(Actions.lose_hp(null, owner, stacks))
		stacks += 1


class Mora:
	extends Power
	## EL MOROSO NO ELIGE. No suma daño: le cambia la regla a la Deuda de abajo —
	## los pagos dejan de reducirla (lo consulta PayDebtAction, mismo patrón que
	## Gangrena↔Pudredumbre). No decae nunca; EL RESCATE paga a pesar de ella
	## (flag force) pero no la quita.

	func _init() -> void:
		id = "mora"


class Embargo:
	extends Power
	## EL ÚLTIMO PELDAÑO, y el único estado del juego que salta del combate a la
	## RUN: al cerrar el combate pierdes 1 carta del MAZO por stack, para siempre.
	## No hace nada durante el combate — el engine cuenta los stacks al terminar
	## (antes del teardown) y RunState ejecuta la pérdida. Autoinfligido: solo tu
	## propia avaricia te lo pone encima.

	func _init() -> void:
		id = "embargo"


class Quemadura:
	extends Power
	## EL FUEGO DEL MAGO: muerde HP = stacks al fin del turno del dueño y mengua
	## 1 — la misma aritmética que la Pudredumbre, otra carne. Se mantiene aparte
	## a propósito: cada mazo tiene su escalera y sus nombres, y mezclar los
	## estados rompería la lectura ("¿por qué mi fuego se llama podredumbre?").

	func _init() -> void:
		id = "quemadura"

	func _on_attach() -> void:
		_listen("turn_ended", _on_turn_ended)

	func _on_turn_ended(p: Dictionary) -> void:
		if p.get("who") != owner or stacks <= 0:
			return
		engine.queue.enqueue(Actions.lose_hp(null, owner, stacks))
		stacks -= 1
		if stacks <= 0:
			owner.remove_power(self)


class Enredo:
	extends Power
	## LA MALA HIERBA NO SE VA SOLA: muerde HP = stacks al fin del turno del
	## dueño y NO decae — se queda hasta el final del combate. Por eso sus
	## importes en carta son bajos: pocos stacks que muerden todos los turnos
	## valen más que muchos que se van.

	func _init() -> void:
		id = "enredo"

	func _on_attach() -> void:
		_listen("turn_ended", _on_turn_ended)

	func _on_turn_ended(p: Dictionary) -> void:
		if p.get("who") != owner or stacks <= 0:
			return
		engine.queue.enqueue(Actions.lose_hp(null, owner, stacks))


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


## Base de los tres candados: no reaccionan a nada, sólo ESTÁN, y decaen un punto
## al empezar tu turno. Quien los consulta es la puerta de `play_card` — un
## estado que prohíbe no puede resolverse en la cola, tiene que preguntarse ANTES
## de que la carta salga. Es la misma forma que ya tenía la maldición sin_ataque,
## pero con caducidad y visible en la tira de estados.
class Candado:
	extends Power

	## Decae al ACABAR tu turno, no al empezarlo. Es la diferencia entre "te sello
	## el turno que viene" y "te sello un turno que no llegas a jugar": el bicho
	## te sella durante SU turno, así que si el candado menguara al empezar el
	## tuyo se evaporaría antes de estorbarte. Con esto, además, un sello puesto
	## al abrir el combate (LA MORDAZA de la espiral) sí muerde el primer turno.
	func _on_attach() -> void:
		_listen("turn_ended", _on_turn_ended)

	func _on_turn_ended(p: Dictionary) -> void:
		if p.get("who") != owner or stacks <= 0:
			return
		stacks -= 1
		if stacks <= 0:
			owner.remove_power(self)


class SelloAtaque:
	extends Candado
	## FAUCES COSIDAS. Mientras dure no puedes jugar cartas de ATAQUE: te quedas
	## con las manos y sin dientes. El escarabajo es quien te las cose.

	func _init() -> void:
		id = "sello_ataque"


class SelloGuardia:
	extends Candado
	## CAPARAZÓN ROTO. Lo contrario: puedes pegar, pero no cubrirte ni curarte —
	## ninguna carta de habilidad sale. Da turnos de carrera hacia delante.

	func _init() -> void:
		id = "sello_guardia"


class Ordalia:
	extends Power
	## LA PRUEBA. No decae sola con el turno: la gasta el propio motor cada vez
	## que resuelves una ordalía (`CombatEngine.resolve_ordeal`), pases o falles.
	## Un stack = una prueba pendiente.

	func _init() -> void:
		id = "ordalia"


class Cerrojo:
	extends Candado
	## CERROJO. No te prohíbe ningún tipo: te limita a CERRAR el turno con tres
	## cartas. La mano sigue entera delante de ti y tienes que elegir tres —
	## el aprieto es de decisión, no de bloqueo.

	func _init() -> void:
		id = "cerrojo"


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
		"deuda":
			return Deuda.new()
		"mora":
			return Mora.new()
		"embargo":
			return Embargo.new()
		"hipoteca":
			return Hipoteca.new()
		"quemadura":
			return Quemadura.new()
		"enredo":
			return Enredo.new()
		"sello_ataque":
			return SelloAtaque.new()
		"sello_guardia":
			return SelloGuardia.new()
		"cerrojo":
			return Cerrojo.new()
		"ordalia":
			return Ordalia.new()
	assert(false, "power desconocido: " + power_id)
	return null
