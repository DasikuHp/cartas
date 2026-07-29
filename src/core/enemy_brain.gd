class_name EnemyBrain
extends RefCounted
## EL CEREBRO. Uno solo para todo el bestiario (ver `brain_store.gd`): cada bicho
## es una boca suya, y lo único que cambia de uno a otro son las ARMAS que tiene.
## Lo que aprendió la larva del primer combate lo sabe el jefe.
##
## Cada turno puntúa las armas del bicho y tira la ruleta. La puntuación es el
## producto de cuatro cosas, y cada una contesta a una pregunta distinta:
##
##   peso     ¿quién es este bicho?        el campo `w` de su intent en el JSON
##   mano     ¿qué vas a poder hacer TÚ?   mira tu mano entera y tu energía
##   contra   ¿con qué mano juegas?        contras escritas por personaje
##   memoria  ¿qué te ha dolido antes?     tácticas compartidas de runs pasadas
##
## VE TU MANO ENTERA. Decisión explícita: sabe cuánto daño puedes meter este
## turno y cuánto te puedes cubrir, y juega en consecuencia — te sella el tipo de
## carta con el que ibas a resolver, se cubre justo cuando cargas, y te mete la
## ordalía en el turno que tenías bueno. No es azar disfrazado: es que te está
## mirando las cartas.
##
## NUNCA toca el stream "combat": pensar no puede cambiarte las cartas que robas.

## Cuánto puede desviar la memoria una táctica respecto de su peso base. Sin
## tope, dos runs desafortunadas convertían al bestiario en un martillo de un
## solo golpe.
const LEARN_MIN := 0.55
const LEARN_MAX := 2.1
## Lo que te ha matado alguna vez pesa más, con techo: el rencor tiene límite.
const KILLER_BONUS := 0.35
const KILLER_MAX := 2.0
## El ritual y la ordalía son golpes de gracia: no se abre la partida con ellos.
const SPECIAL_FROM_TURN := 3

## LAS CONTRAS, escritas a mano. El punto débil de cada mano es de DISEÑO, no
## algo que haya que descubrir a base de morir: el bestiario lo sabe de nacimiento
## y encima lo afina con lo que aprende de ti.
##
##   leproso  su veneno MADURA: cuanto más dura el combate, peor para el bicho.
##            Luego: rematar rápido, y cortarle las habilidades, que es de donde
##            salen la pudredumbre y las vendas.
##   burgués  vive de encadenar cartas baratas y de PAGAR la deuda a tiempo.
##            Luego: cerrojo y robo — quitarle cartas es quitarle el motor.
##   mago     encadena elementos en el mismo turno y su daño va en los ataques.
##            Luego: cerrojo para romper la cadena y sellarle los ataques.
const COUNTERS := {
	"leproso": {"attack": 1.25, "heal": 1.3, "seal_cards:skill": 1.5, "ritual": 1.2},
	"burgues": {"apply_power:cerrojo": 1.6, "steal_cards": 1.4, "attack": 0.9},
	"mago": {"apply_power:cerrojo": 1.5, "seal_cards:attack": 1.4, "ordeal": 1.3},
}

var _profile: Dictionary = {}    # el trozo de BrainStore de este personaje


func setup(profile: Dictionary) -> EnemyBrain:
	_profile = profile
	return self


## Cómo se llama una táctica en la memoria compartida. Es lo que hace que el
## cerebro sea UNO: dos bichos distintos que sellan ataques escriben y leen la
## MISMA casilla, así que aprender le sirve a los dos.
static func tactic_key(intent: Dictionary) -> String:
	var move := String(intent.get("move", ""))
	match move:
		"apply_power":
			return "apply_power:%s" % String(intent.get("power", ""))
		"seal_cards":
			return "seal_cards:%s" % String(intent.get("card_type", "attack"))
	return move


## Elige la intención de `e` mirando el combate real.
func choose(engine, e) -> Dictionary:
	var intents: Array = e.template.intents
	if intents.is_empty():
		return {}
	var vista := _read_hand(engine)
	var scores: Array[float] = []
	var total := 0.0
	for it in intents:
		var s := _score(engine, e, it, vista)
		scores.append(s)
		total += s
	if total <= 0.0:
		# Todo vetado por contexto (turno 1 de un bicho que sólo tiene
		# especiales): que pegue, que es lo que sabe hacer siempre.
		return intents[0]
	var roll: float = engine.rng.randf01("ai") * total
	var acc := 0.0
	for i in intents.size():
		acc += scores[i]
		if roll <= acc:
			return intents[i]
	return intents[intents.size() - 1]


func _score(engine, e, intent: Dictionary, vista: Dictionary) -> float:
	var w := float(intent.get("w", 1.0))
	if w <= 0.0:
		return 0.0
	var key := tactic_key(intent)
	return w * _context(engine, e, intent, vista) * _counter(engine, key) * _learned(key)


# --- Lo que ve en tu mano -----------------------------------------------------

## TU MANO, LEÍDA. Cuánto puedes pegar y cuánto puedes cubrirte con la energía
## que te queda, y de qué tipo son las cartas que tienes. Es información
## completa a propósito (decisión del 28 jul): el bestiario juega con tus cartas
## a la vista.
func _read_hand(engine) -> Dictionary:
	var out := {"dano": 0, "bloqueo": 0, "ataques": 0, "skills": 0, "cartas": 0}
	if engine.db == null:
		return out
	var energia: int = engine.player.energy
	# Lo que ya está sellado NO cuenta como carta que puedas usar: la pregunta es
	# qué PUEDES hacer este turno, no qué llevas encima.
	var veta_ataques: bool = engine.player.power_stacks("sello_ataque") > 0
	var veta_skills: bool = engine.player.power_stacks("sello_guardia") > 0
	# Se evalúan de la más barata a la más cara: es el orden en que un jugador
	# exprime el turno, así que da la estimación honesta de lo que TE CABE hacer.
	var mano: Array = engine.cards.hand.duplicate()
	mano.sort_custom(func(a, b) -> bool:
		return a.effective_cost(engine.db) < b.effective_cost(engine.db))
	for ci in mano:
		var es_ataque: bool = ci.effective_type(engine.db) == "attack"
		if (es_ataque and veta_ataques) or (not es_ataque and veta_skills):
			continue
		out["cartas"] = int(out["cartas"]) + 1
		if es_ataque:
			out["ataques"] = int(out["ataques"]) + 1
		else:
			out["skills"] = int(out["skills"]) + 1
		var coste: int = ci.effective_cost(engine.db)
		if coste > energia:
			continue
		energia -= coste
		for eff in CombatEngine.flatten_effects(ci.effective_effects(engine.db)):
			var op := String(eff.get("op", ""))
			if op == "damage" and String(eff.get("target", "enemy")) != "self":
				out["dano"] = int(out["dano"]) + int(eff.get("amount", 0))
			elif op == "block":
				out["bloqueo"] = int(out["bloqueo"]) + int(eff.get("amount", 0))
	return out


# --- Contexto -----------------------------------------------------------------

## Cada regla contesta a una pregunta que se haría un jugador humano sentado en
## la silla del bicho, y por eso se lee entera de un vistazo.
func _context(engine, e, intent: Dictionary, vista: Dictionary) -> float:
	var move := String(intent.get("move", ""))
	var player = engine.player
	var k := 1.0
	var dano_tuyo := int(vista["dano"])
	var bloqueo_tuyo := int(vista["bloqueo"])
	match move:
		"attack":
			# Pegarle a un escudo puesto es tirar el turno.
			k *= 1.0 + 0.7 * (1.0 - clampf(float(player.block) / 12.0, 0.0, 1.0))
			# Rematar es prioritario: si el golpe te mata, va.
			if player.hp <= int(intent.get("amount", 0)) + e.power_stacks("strength"):
				k *= 3.0
			# Y si en la mano no tienes con qué cubrirte, es el momento.
			if bloqueo_tuyo <= 3:
				k *= 1.3
		"block":
			# Se cubre cuando TÚ vas cargado, no por costumbre.
			k *= 0.4 + 1.3 * clampf(float(dano_tuyo) / 16.0, 0.0, 1.6)
			k *= 0.6 + 1.2 * (1.0 - float(e.hp) / float(maxi(e.max_hp, 1)))
		"heal":
			k *= 0.2 + 2.2 * (1.0 - float(e.hp) / float(maxi(e.max_hp, 1)))
			# Curarse mientras le llueve encima no sirve de nada.
			if dano_tuyo >= e.hp:
				k *= 0.3
		"apply_power":
			var id := String(intent.get("power", ""))
			var sobre_ti: bool = intent.get("target", "player") == "player"
			# No malgastar: si ya te clavó seis de ese estado, cambia de arma.
			if sobre_ti and player.power_stacks(id) >= 6:
				k *= 0.25
			if not sobre_ti and e.power_stacks(id) >= 5:
				k *= 0.35
			# EL CERROJO se pone cuando tienes mano para hacer daño de verdad:
			# limitar a tres cartas a quien sólo puede jugar dos no hace nada.
			if id == "cerrojo":
				if int(vista["cartas"]) <= Powers.CERROJO_LIMIT:
					k *= 0.2
				else:
					k *= 1.0 + 0.9 * clampf(float(dano_tuyo) / 14.0, 0.0, 1.5)
		"steal_cards":
			k *= 0.6 + 1.2 * clampf(float(engine.cards.draw_pile.size()) / 10.0, 0.0, 1.0)
		"seal_cards":
			# SELLA LO QUE TIENES EN LA MANO. No lo que sueles jugar: lo que
			# tienes AHORA. Aquí es donde más se nota que te ve las cartas.
			var quiere_ataque := String(intent.get("card_type", "attack")) == "attack"
			var en_mano := int(vista["ataques"]) if quiere_ataque else int(vista["skills"])
			var total_mano := maxi(int(vista["cartas"]), 1)
			k *= 0.35 + 1.9 * (float(en_mano) / float(total_mano))
			# Y pesa más si con eso te quita justo tu plan del turno.
			if quiere_ataque and dano_tuyo >= 10:
				k *= 1.4
			if not quiere_ataque and bloqueo_tuyo >= 8:
				k *= 1.4
			if player.power_stacks("sello_ataque") > 0 \
					or player.power_stacks("sello_guardia") > 0:
				k *= 0.2   # ya está sellado: insistir no aporta
		"ritual", "ordeal":
			if engine.turn < SPECIAL_FROM_TURN:
				return 0.0
			# El especial se guarda para cuando la cosa se le pone fea.
			k *= 1.0 + 1.4 * (1.0 - float(e.hp) / float(maxi(e.max_hp, 1)))
			if move == "ordeal":
				# LA ORDALÍA vale lo que valga el turno que te quita: si venías
				# con una mano cargada, quitártelo duele el doble.
				k *= 0.7 + 1.3 * clampf(float(dano_tuyo) / 14.0, 0.0, 1.6)
				if player.power_stacks("ordalia") > 0:
					return 0.0   # una prueba a la vez; encadenarlas es ensañarse
	return maxf(k, 0.0)


# --- Contras por personaje ----------------------------------------------------

## Lo escrito a mano: el punto débil de cada mano es de diseño y el bestiario
## nace sabiéndolo. Un personaje sin contras escritas simplemente no recibe
## ajuste — no rompe nada.
func _counter(engine, key: String) -> float:
	var tabla: Dictionary = COUNTERS.get(String(engine.character), {})
	return float(tabla.get(key, 1.0))


# --- Memoria compartida -------------------------------------------------------

## Lo aprendido de TI, no de un bicho concreto: las tácticas viven en una sola
## tabla y las heredan todos los que sepan usarlas.
func _learned(key: String) -> float:
	var tacticas: Dictionary = _profile.get("tacticas", {})
	var k := 1.0
	if tacticas.size() >= 2:
		var mean := 0.0
		for t in tacticas:
			mean += float(tacticas[t])
		mean /= float(tacticas.size())
		if mean > 0.01:
			k = clampf(float(tacticas.get(key, mean)) / mean, LEARN_MIN, LEARN_MAX)
	# Y el rencor: lo que ya te remató alguna vez sube, con techo.
	var muertes := int(_profile.get("muertes", {}).get(key, 0))
	if muertes > 0:
		k *= minf(1.0 + KILLER_BONUS * float(muertes), KILLER_MAX)
	return k
