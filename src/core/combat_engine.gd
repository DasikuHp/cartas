class_name CombatEngine
extends RefCounted
## Orquestador del combate: FSM de fases, energía, intents SIEMPRE visibles (GDD
## pilar 4), traducción de effects de carta a acciones, y cola central (R1-R6).
## R5: la cola se drena por completo antes de cada cambio de fase.

enum Phase { SETUP, PLAYER_TURN_START, PLAYER_MAIN, PLAYER_TURN_END, ENEMY_TURN, VICTORY, DEFEAT }

const BASE_ENERGY: int = 3
## Lo que se les descuenta de vida a los bichos en la PRIMERA vuelta de la
## espiral. Sólo ahí: la vuelta 2 ya juega con los números del bestiario.
const INDULGENCIA := 0.88
const BASE_DRAW: int = 5

var phase: int = Phase.SETUP
var turn: int = 0
var bus := EventBus.new()
var queue := ActionQueue.new()
var db: Db
var rng: RngService
var player: Combatant
var enemies: Array = []          # de EnemyUnit
var cards := CardGroup.new()
var plasma_dropped: int = 0
var played_template_ids: Array = []   # historial para symbiosis "played_this_combat" (§4.2)
## Cuántas cartas llevas jugadas ESTE turno. Lo lee el Cerrojo, que limita el
## número de cartas y no su tipo. Se pone a cero en `_begin_player_turn`.
var cards_played_this_turn: int = 0
## Ordalía pendiente de resolver por la UI: {"hits": n, "window": segundos}.
## Vacío = no hay prueba. El motor no espera a nadie: si nadie la resuelve
## (tests, bots headless) el combate sigue su curso.
var pending_ordeal: Dictionary = {}
## El cerebro del bestiario. `null` = los enemigos van a ciclo/azar como siempre
## (tests viejos, harness). Lo inyecta RunState con el perfil aprendido.
var brain: EnemyBrain = null
## Reglas de la vuelta de la espiral en la que se juega este combate. Las decide
## RunState; el motor sólo las obedece. Vacío = primera vuelta.
var modifiers: Dictionary = {}
## Cuánto te dolió cada TÁCTICA en este combate: {clave_de_táctica: dolor}. No se
## indexa por bicho a propósito — el cerebro es uno solo y la táctica se aprende
## una vez para todos (`EnemyBrain.tactic_key`). Sale por `result()`.
var brain_log: Dictionary = {}
var _cards_by_type: Dictionary = {"attack": 0, "skill": 0}
## Con cuánto bloqueo puesto te pillaron los golpes: dice si eres de cubrirte o
## de correr hacia delante. Media de las veces que te pegaron.
var _block_when_hit: Array = []
## Qué táctica te remató. Lo que te MATA no se promedia, se cuenta.
var _killed_by: String = ""
## Uids de las pústulas nacidas en combate. NEGATIVOS y por debajo de los uids de
## nacimiento por sacrificio, para que jamás choquen con los de la run.
var _born_pustula: int = -10000
## ¿Te han tocado en todo el combate? Es la mitad del sistema de DEDOS: salir sin
## un rasguño paga el doble y encadena racha. Cuenta cualquier pérdida de vida,
## también la de tus propios estados: si te envenenas tú, te han tocado.
var _took_damage: bool = false
## Qué baraja está jugando el jugador ("leproso"/"burgues"/"mago"). Lo inyecta
## RunState al montar el combate y lo leen los RITUALES, que castigan al
## arquetipo: el mismo ataque pudre al leproso, endeuda al burgués y quema al mago.
var character: String = "leproso"


class EnemyUnit:
	extends Combatant
	var template: EnemyTemplate
	var intent_index: int = 0
	var current_intent: Dictionary = {}
	## Cartas que este bicho te ha ROBADO del mazo. Vuelven al descarte cuando
	## muere o cuando acaba el combate: robar no es destruir.
	var stolen_cards: Array = []
	## SU GRIETA. Todo lo que respira teme a un elemento, y sólo el MAGO la ve.
	## Golpearle con ése atraviesa la coraza: la penetración de armadura no es una
	## estadística del mazo, es el premio por leer al enemigo.
	var elemento: String = ""

	static func from_template(t: EnemyTemplate) -> EnemyUnit:
		var e := EnemyUnit.new()
		e.template = t
		e.display_name = t.name
		e.max_hp = t.max_hp
		e.hp = t.max_hp
		return e


## Los cuatro elementos del mago. Cada bicho nace temiendo a UNO.
const ELEMENTOS := ["fuego", "escarcha", "hierba", "arcano"]
## LA MONEDA DEL BURGUÉS. No vive en ocho cartas: es el idioma del mazo. Cada vez
## que pega y cada vez que paga, tira. Cara dobla el golpe o parte la factura;
## cruz le apunta un punto más de DEUDA. Se usa desde el turno 1 y sin fusionar
## nada — que era el problema: la moneda estaba escrita pero no sonaba nunca.
const MONEDA_MULT := 2.0
const MONEDA_CASTIGO := 1

## La sala del tutorial: un combate sin enemigos que NO se puede ganar. Se sale
## por el botón del ítem ¿AYUDA?, no matando a nadie.
var sala_ayuda: bool = false
## LA PRIMERA MANO DE LA RUN son las TRES FIADAS y nada más. Es la continuación
## de la animación del contrato: las tres caen a la mano y con esas empiezas. A
## partir del turno 2 se roba normal.
var apertura_fiadas: bool = false
## Multiplicador de daño de LA CARTA que se está jugando ahora mismo. Lo pone la
## moneda del burgués. Vive aquí y no en el Combatant porque dura exactamente lo
## que dura una carta: `play_card` lo pone y lo quita.
var _mult_carta: float = 1.0


func start(p_db: Db, p_rng: RngService, p_player: Combatant, deck: Array, enemy_ids: Array) -> void:
	db = p_db
	rng = p_rng
	player = p_player
	for eid in enemy_ids:
		var unit := EnemyUnit.from_template(db.enemy(eid))
		# HOSTILIDAD: lo que crecen los bichos en las vueltas de la espiral que ya
		# no estrenan regla. Es la parte aburrida del "sin fin" y por eso llega la
		# última, cuando ya no queda regla nueva que inventar.
		var host := int(modifiers.get("hostilidad", 0))
		if host > 0:
			unit.max_hp = int(round(float(unit.max_hp) * (1.0 + 0.14 * float(host))))
		# LA PRIMERA VUELTA PERDONA un poco: los bichos entran con menos vida que
		# la que dice el bestiario. De la segunda en adelante, valores completos —
		# el juego sólo te da margen mientras no sabe si vas a aguantar.
		elif bool(modifiers.get("indulgencia", false)):
			unit.max_hp = int(round(float(unit.max_hp) * INDULGENCIA))
		unit.hp = unit.max_hp
		# Su grieta, por el stream "ai": no toca el barajado ni el botín, así que
		# dos runs con la misma semilla siguen robando lo mismo.
		unit.elemento = String(rng.pick("ai", ELEMENTOS))
		enemies.append(unit)
		_roll_intent(unit)
	cards.setup(deck, rng)
	for ci in deck:
		for c in ci.curses:
			active_curses[c] = true
	_apply_cycle_modifiers()
	# "Sin que te toquen" se mide por EVENTO y no mirando el HP en el turno
	# enemigo: así cuenta igual el veneno que te comes al final de tu turno o la
	# sangría de una maldición. Cualquier punto de vida perdido rompe la racha.
	bus.subscribe("damage_dealt", _on_player_hurt)
	bus.subscribe("hp_lost", _on_player_hurt)
	bus.emit_event("combat_started", {"enemies": enemies})
	_begin_player_turn()


## LAS REGLAS DE LA ESPIRAL, aplicadas al empezar el combate. Vienen ya decididas
## desde RunState (`modifiers`): el motor no sabe en qué vuelta va, sólo qué le
## han puesto encima. Vacío = combate de la primera vuelta, como siempre.
func _apply_cycle_modifiers() -> void:
	if modifiers.is_empty():
		return
	var host := int(modifiers.get("hostilidad", 0))
	if host > 0:
		for e in enemies:
			e.add_power(self, "strength", host)
	# LA VIGILIA: entras con la prueba ya encima, antes de tocar una carta.
	var ordalias := int(modifiers.get("ordalia_inicial", 0))
	if ordalias > 0:
		player.add_power(self, "ordalia", ordalias)
	# LA MORDAZA: uno de los dos tipos de carta entra sellado. Cuál, lo decide el
	# stream "ai" — no el de combate, que barajaría distinto tu mazo.
	if bool(modifiers.get("sello_inicial", false)):
		var cual := "sello_ataque" if rng.randf01("ai") < 0.5 else "sello_guardia"
		player.add_power(self, cual, 1)


## Intents visibles: SIEMPRE consultable, no negociable (GDD §5).
func current_intents() -> Array:
	var out: Array = []
	for e in enemies:
		if e.is_alive():
			out.append({"enemy": e, "intent": e.current_intent.duplicate(true)})
	return out


## ¿Se puede jugar esta carta AHORA? Devuelve el motivo, no sólo un bool: la UI
## necesita poder decir POR QUÉ una carta está apagada (sin energía no es lo
## mismo que sellada), y `play_card` necesita la misma respuesta sin duplicar las
## reglas en dos sitios.
func can_play(ci: CardInstance, target = null) -> Dictionary:
	if phase != Phase.PLAYER_MAIN:
		return {"ok": false, "reason": "fase"}
	# Hay un bote de DOBLE O NADA esperando decisión: no se juega nada más hasta
	# cobrarlo o perderlo. Sin esto una segunda carta podría matar al objetivo
	# del bote y dejar daño diferido apuntando a un cadáver.
	if not pending_double.is_empty():
		return {"ok": false, "reason": "bote"}
	if not ci.is_implemented(db):
		return {"ok": false, "reason": "sin_implementar"}
	if not cards.hand.has(ci):
		return {"ok": false, "reason": "no_en_mano"}
	var ctype_pre := ci.effective_type(db)
	if active_curses.has("sin_ataque") and ctype_pre == "attack":
		return {"ok": false, "reason": "maldicion"}
	# LOS CANDADOS del bestiario. Van juntos y antes que el coste: que te digan
	# "sellada" pesa más que "no te llega la energía".
	if ctype_pre == "attack" and player.power_stacks("sello_ataque") > 0:
		return {"ok": false, "reason": "sello_ataque"}
	if ctype_pre != "attack" and player.power_stacks("sello_guardia") > 0:
		return {"ok": false, "reason": "sello_guardia"}
	if player.power_stacks("cerrojo") > 0 and cards_played_this_turn >= Powers.CERROJO_LIMIT:
		return {"ok": false, "reason": "cerrojo"}
	var cost_pre := Seals.cost_of(ci, ci.effective_cost(db))
	if free_next_card:
		cost_pre = 0
	if cost_pre > player.energy:
		return {"ok": false, "reason": "energia"}
	var effs_pre := ci.effective_effects(db)
	if (_effects_need_enemy_target(flatten_effects(effs_pre))
			or _effects_need_enemy_target(flatten_effects(_symbiosis_effects(ci)))) \
			and (target == null or not target.is_alive()):
		return {"ok": false, "reason": "sin_objetivo"}
	return {"ok": true, "reason": ""}


func play_card(ci: CardInstance, target = null) -> bool:
	if phase != Phase.PLAYER_MAIN:
		return false
	# Hay un bote de DOBLE O NADA esperando decisión: no se juega nada más hasta
	# cobrarlo o perderlo. Sin esto una segunda carta podría matar al objetivo
	# del bote y dejar daño diferido apuntando a un cadáver.
	if not pending_double.is_empty():
		return false
	if not ci.is_implemented(db):
		return false
	if not cards.hand.has(ci):
		return false
	if active_curses.has("sin_ataque") and ci.effective_type(db) == "attack":
		return false
	# Los candados del bestiario: sellos por tipo de carta y cerrojo por número
	# de cartas jugadas este turno. Aquí, con el resto de puertas — el motivo
	# legible para la UI lo da `can_play`.
	var gate := can_play(ci, target)
	if not bool(gate["ok"]) and String(gate["reason"]) in \
			["sello_ataque", "sello_guardia", "cerrojo"]:
		bus.emit_event("play_blocked", {"card": ci, "reason": gate["reason"]})
		return false
	var cost := Seals.cost_of(ci, ci.effective_cost(db))
	if free_next_card:
		cost = 0
	if cost > player.energy:
		return false
	var effs := ci.effective_effects(db)
	# Simbiosis (GDD §4.2): condición evaluada AL JUGAR, con la mano/historial de
	# ese momento; los efectos extra se encolan tras los base (misma FIFO, R1-R6).
	var extra := _symbiosis_effects(ci)
	# La puerta de objetivo mira los efectos APLANADOS: el daño de una tirada
	# vive dentro de win/lose, y sin aplanar una Cara o Cruz jugada sin objetivo
	# ganaría la tirada para que el daño muriese en un fizzle silencioso.
	if (_effects_need_enemy_target(flatten_effects(effs))
			or _effects_need_enemy_target(flatten_effects(extra))) \
			and (target == null or not target.is_alive()):
		return false
	player.energy -= cost
	# LA MONEDA, antes de nada: si sale cara el golpe de esta carta vale doble, y
	# si sale cruz te lo apunta. Sólo el burgués la lleva encima.
	_mult_carta = 1.0
	if character == "burgues" and ci.effective_type(db) == "attack":
		_mult_carta = _tirar_moneda("golpe")
	free_next_card = false
	ci.times_played += 1
	cards_played_this_turn += 1
	# Para el cerebro: qué tipo de cartas juegas de verdad. De aquí sale que un
	# bicho decida sellarte los ataques y no la guardia.
	var tipo := ci.effective_type(db)
	_cards_by_type[tipo] = int(_cards_by_type.get(tipo, 0)) + 1
	var ctype := ci.effective_type(db)
	# Una carta nacida de un sacrificio se consume siempre, diga lo que diga la
	# plantilla: ese es el precio de haberla creado a mitad de turno.
	# Una PÚSTULA siempre se va: pinche o se pudra, no vuelve al mazo.
	var exhausts := ci.ephemeral or ci.pustula or Seals.forces_exhaust(ci)
	# Los sellos reescriben los efectos ANTES de encolarlos, y el Enjambre hace
	# que toda la carta se resuelva dos veces.
	effs = Seals.transform(ci, effs, player)
	for _rep in range(Seals.repeats(ci) - 1):
		effs += Seals.transform(ci, ci.effective_effects(db), player)
	for eff in effs:
		if eff.get("op", "") == "exhaust_self":
			exhausts = true
		else:
			_enqueue_effect(eff, ctype, target, ci)
	for eff in extra:
		if eff.get("op", "") != "exhaust_self":
			_enqueue_effect(eff, ctype, target, ci)
	_mult_carta = 1.0
	if Seals.has(ci, "coro"):
		free_next_card = true
	_register_played(ci)
	if not extra.is_empty():
		bus.emit_event("symbiosis_triggered", {"card": ci})
	if exhausts:
		cards.exhaust_card(ci)
		_dejar_pustula(ci)
	else:
		cards.discard_card(ci)
	queue.resolve_all(self)
	bus.emit_event("card_played", {"card": ci})
	_check_combat_end()
	return true


## Maldiciones activas: se leen del MAZO al empezar el combate, no de la mano.
## Una aberracion te pesa por EXISTIR en el mazo, la juegues o no. Ese es el
## precio real de haber absorbido por encima de tu rango.
var active_curses: Dictionary = {}
## Lo deja puesto el Sello del Coro: la SIGUIENTE carta cuesta 0.
var free_next_card: bool = false
## EL BOTE del DOBLE O NADA: al ganar la tirada de una carta `doble`, los efectos
## del brazo cara NO se aplican — se guardan aquí y el jugador decide COBRAR (se
## aplican ×mult) o RELANZAR (ganar dobla el mult; perder pierde el bote entero,
## aplica el brazo cruz y suma 2 de DEUDA por relance ya ganado). Mientras haya
## bote, play_card y end_turn se bloquean: la apuesta secuestra el turno, no la
## partida — perder o cobrar siempre lo cierra.
var pending_double: Dictionary = {}   # {effects, lose, mult, relances, max, target, ctype, card}
## Stacks de EMBARGO al cerrar el combate, capturados ANTES del teardown (que
## limpia los powers). RunState los cobra quitando cartas del mazo de la run.
var embargo_final: int = 0


const SACRIFICE_COST := 1

## SACRIFICIO (fusión táctica, dentro del turno). Cuesta 1 de energía, consume
## las dos cartas de la MANO y devuelve una carta nacida de ellas — por receta si
## el par tiene punta de tenedor, genérica si no. La resultante se consume al
## jugarse (`ephemeral`), así que no engorda el mazo: es tempo, no construcción.
## La fusión permanente sigue siendo la de plasma entre combates (§4.1).
func can_sacrifice(a: CardInstance, b: CardInstance) -> Dictionary:
	if phase != Phase.PLAYER_MAIN:
		return {"ok": false, "reason": "fuera_de_turno"}
	if player.energy < SACRIFICE_COST:
		return {"ok": false, "reason": "sin_energia"}
	if a == b:
		return {"ok": false, "reason": "misma_instancia"}
	if not cards.hand.has(a) or not cards.hand.has(b):
		return {"ok": false, "reason": "no_en_mano"}
	# Una híbrida SÍ vuelve al cuenco: es la misma regla que la amalgama, y volver a
	# fundir es como se sube de peldaño. Lo que nace del altar sigue siendo efímero,
	# así que aquí no engorda nada.
	if not a.is_implemented(db) or not b.is_implemented(db):
		return {"ok": false, "reason": "carta_spec"}
	# La carne no se funde con el oro: un par cruzado no tiene identidad autorada
	# en ninguna tabla, y aquí no se fabrican amalgamas genéricas.
	if db.card(a.template_id).deck != db.card(b.template_id).deck:
		return {"ok": false, "reason": "mazos_distintos"}
	if Fusion.recipe_for(a, b, db) == "" \
			and not Fusion.compatible(db.card(a.template_id).family,
				db.card(b.template_id).family, db.fusion_blocked):
		return {"ok": false, "reason": "familias_incompatibles"}
	return {"ok": true, "reason": ""}


func sacrifice(a: CardInstance, b: CardInstance, p_uid: int) -> CardInstance:
	if not can_sacrifice(a, b)["ok"]:
		return null
	player.energy -= SACRIFICE_COST
	var born := Fusion.fuse(a, b, db, p_uid)
	born.ephemeral = true
	cards.exhaust_card(a)
	cards.exhaust_card(b)
	cards.hand.append(born)
	bus.emit_event("sacrificed", {"a": a, "b": b, "born": born})
	return born


func end_turn() -> void:
	if phase != Phase.PLAYER_MAIN:
		return
	if not pending_double.is_empty():
		return
	phase = Phase.PLAYER_TURN_END
	bus.emit_event("turn_ended", {"who": player})
	queue.resolve_all(self)
	cards.discard_hand()
	if _check_combat_end():
		return
	phase = Phase.ENEMY_TURN
	for e in enemies:
		if not e.is_alive():
			continue
		e.reset_block()
		bus.emit_event("turn_started", {"who": e})
		queue.resolve_all(self)
		if not e.is_alive():
			continue
		# El cerebro sólo aprende de lo que DUELE, así que hay que medirlo: se
		# fotografía tu estado antes y después de que el bicho actúe.
		var hp_antes := player.hp
		var estados_antes := _player_power_total()
		if hp_antes > 0:
			_block_when_hit.append(player.block)
		_execute_intent(e)
		queue.resolve_all(self)
		_log_pain(e, hp_antes - player.hp + _player_power_total() - estados_antes)
		bus.emit_event("turn_ended", {"who": e})
		queue.resolve_all(self)
		_roll_next_intent(e)
		if _check_combat_end():
			return
	_begin_player_turn()


func _on_player_hurt(p: Dictionary) -> void:
	if p.get("target") == player and int(p.get("hp_lost", p.get("amount", 0))) > 0:
		_took_damage = true


static func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for v in values:
		total += float(v)
	return total / float(values.size())


## LAS PÚSTULAS. Una carta que SE DESVANECE deja un residuo: una carta de coste 0
## con el nombre y la cara de la que se fue, y una tirada al jugarla — o pincha
## por 2, o se pudre y desaparece.
##
## Solo las que NO están fiadas dejan pústula: lo que le debes al tendero no te
## deja residuo, te deja factura. Y la pústula tampoco deja pústula, o el mazo se
## llenaría solo hasta reventar.
func _dejar_pustula(ci: CardInstance) -> void:
	if ci.prestada or ci.pustula:
		return
	_born_pustula -= 1
	var p := CardInstance.create(ci.template_id, _born_pustula)
	p.pustula = true
	p.ephemeral = false
	cards.discard_pile.append(p)
	bus.emit_event("pustula_nace", {"origen": ci, "pustula": p})


## Suma de todos los estados que llevas encima. No distingue cuál: para medir el
## dolor sólo importa cuánto te acaban de cargar.
func _player_power_total() -> int:
	var n := 0
	for p in player.powers:
		n += p.stacks
	return n


## Anota lo que dolió la TÁCTICA que el bicho acaba de usar. La clave es la
## táctica, no el bicho: si dos criaturas distintas te sellan los ataques, las dos
## escriben en la misma casilla y las dos aprenden de la otra. Eso es el cerebro
## único.
func _log_pain(e: EnemyUnit, dolor: int) -> void:
	var key := EnemyBrain.tactic_key(e.current_intent)
	if key == "":
		return
	# Media dentro del combate: una táctica usada tres veces cuenta como una.
	var previo := float(brain_log.get(key, -1.0))
	brain_log[key] = float(dolor) if previo < 0.0 else (previo + float(dolor)) * 0.5
	if not player.is_alive() and _killed_by == "":
		_killed_by = key


## API para DrawAction/GainEnergyAction.
func draw_cards(n: int) -> void:
	cards.draw(n)


func gain_energy(n: int) -> void:
	player.energy += n


func result() -> Dictionary:
	return {
		"victory": phase == Phase.VICTORY,
		"defeat": phase == Phase.DEFEAT,
		"turn": turn,
		"player_hp": player.hp,
		# EL TECHO SALE DEL COMBATE. Lo que el leproso paga con `pagar_vida_max` es
		# permanente, y el Combatant del combate muere al acabar: si el máximo no
		# viajara de vuelta aquí, la carta más cara del mazo saldría gratis en
		# cuanto empezara el combate siguiente.
		"player_max_hp": player.max_hp,
		"plasma_dropped": plasma_dropped,
		"embargo_stacks": embargo_final,
		"sin_dano": not _took_damage,
		# Lo que el bestiario se lleva aprendido de este combate. Lo digiere
		# BrainStore al volver a la run; el motor no escribe ficheros.
		"brain": {
			"tacticas": brain_log.duplicate(true),
			"ataques": int(_cards_by_type["attack"]),
			"skills": int(_cards_by_type["skill"]),
			"bloqueo_medio": _mean(_block_when_hit),
			"muerto_por": _killed_by,
		},
	}


# --- Doble o nada -------------------------------------------------------------

## COBRAR: aplica el bote (brazo cara × mult) y cierra la apuesta. También es el
## destino del `cancelled` del panel — salir del tenedor jamás deja el bote
## colgado, se cobra y ya.
func double_collect() -> void:
	if pending_double.is_empty():
		return
	var pd := pending_double
	pending_double = {}
	# El ×2 de la moneda se guardó al abrir el bote: se vuelve a poner para
	# encolar y se quita justo después, que es lo mismo que hace `play_card`.
	_mult_carta = float(pd.get("moneda", 1.0))
	for i in int(pd["mult"]):
		for eff in pd["effects"]:
			_enqueue_effect(eff, pd["ctype"], pd["target"], pd["card"])
	_mult_carta = 1.0
	queue.resolve_all(self)
	bus.emit_event("double_closed", {"won": true, "mult": pd["mult"], "card": pd["card"]})
	_check_combat_end()


## RELANZAR: nueva tirada. Cara dobla el mult y el bote sigue en la mesa; cruz
## pierde el bote entero, aplica el brazo cruz y cobra 2 de DEUDA por cada
## relance que ya habías ganado — una racha mala es un evento, no un "no pasa nada".
func double_relaunch() -> void:
	if pending_double.is_empty():
		return
	if int(pending_double["relances"]) >= int(pending_double["max"]):
		double_collect()
		return
	var won := rng.randi_range("combat", 0, 1) == 1
	bus.emit_event("flip_resolved", {"won": won, "card": pending_double["card"]})
	if won:
		pending_double["mult"] = int(pending_double["mult"]) * 2
		pending_double["relances"] = int(pending_double["relances"]) + 1
		bus.emit_event("double_offered", {"card": pending_double["card"],
			"mult": pending_double["mult"], "relances": pending_double["relances"]})
		return
	var pd := pending_double
	pending_double = {}
	for eff in pd["lose"]:
		_enqueue_effect(eff, pd["ctype"], pd["target"], pd["card"])
	if int(pd["relances"]) > 0:
		queue.enqueue(Actions.apply_power(player, player, "deuda", 2 * int(pd["relances"])))
	queue.resolve_all(self)
	bus.emit_event("double_closed", {"won": false, "mult": 0, "card": pd["card"]})
	_check_combat_end()


func _any_enemy_alive() -> bool:
	for e in enemies:
		if e.is_alive():
			return true
	return false


## Resuelve la ordalía pendiente. La llama la UI cuando el jugador acaba la
## prueba: si la pasa, sigue su turno con normalidad; si falla, PIERDE EL TURNO
## entero — la mano se descarta y los bichos actúan. Gasta un stack pase lo que
## pase, para que una ordalía no se quede pegada para siempre.
func resolve_ordeal(passed: bool) -> void:
	if pending_ordeal.is_empty():
		return
	pending_ordeal = {}
	var p := player.get_power("ordalia")
	if p != null:
		p.stacks -= 1
		if p.stacks <= 0:
			player.remove_power(p)
	bus.emit_event("ordeal_resolved", {"passed": passed})
	if not passed:
		end_turn()


## Aplana efectos ANIDADOS (los brazos win/lose de las tiradas) en una lista
## plana. Lo usan la puerta de objetivo y la mano-cursor: los dos necesitan saber
## qué PUEDE hacer la carta, gane o pierda.
static func flatten_effects(effs: Array) -> Array:
	var out: Array = []
	for eff in effs:
		if eff.get("op", "") == "flip":
			out.append_array(flatten_effects(eff.get("win", []) as Array))
			out.append_array(flatten_effects(eff.get("lose", []) as Array))
		else:
			out.append(eff)
	return out


func _begin_player_turn() -> void:
	turn += 1
	phase = Phase.PLAYER_TURN_START
	player.reset_block()
	player.energy = BASE_ENERGY
	cards_played_this_turn = 0
	# Las maldiciones muerden aqui: antes de que puedas hacer nada.
	if active_curses.has("fragil"):
		player.energy = maxi(0, player.energy - 1)
	if active_curses.has("sangria"):
		queue.enqueue(Actions.lose_hp(null, player, 2))
	bus.emit_event("turn_started", {"who": player})
	queue.resolve_all(self)
	var draw_n := BASE_DRAW
	if active_curses.has("ciego"):
		draw_n = maxi(1, draw_n - 1)
	# LA USURA (espiral): una carta menos, cada turno, para siempre.
	draw_n = maxi(1, draw_n - int(modifiers.get("robo_menos", 0)))
	# LA SALA DE AYUDA entra con la mano VACÍA: las cartas las reparte el propio
	# tutorial al final, cayendo desde el contrato. Repartirlas antes destripaba
	# el orden de lo que se explica.
	if sala_ayuda:
		draw_n = 0
	if apertura_fiadas and turn == 1:
		# Exactamente las tres que te acaba de soltar el contrato. Si por lo que
		# sea no estuvieran, se completa robando: nunca se empieza sin mano.
		var puestas := cards.draw_specific(func(ci: CardInstance) -> bool:
			return ci.prestada, 3)
		if puestas.size() < 3:
			cards.draw(3 - puestas.size())
	else:
		cards.draw(draw_n)
	if _check_combat_end():
		return
	# EL CEREBRO DECIDE CON TU MANO DELANTE. La intención se vuelve a elegir AQUÍ,
	# después de que robes, y no al acabar el turno enemigo — entonces tu mano
	# estaba descartada y el bicho habría elegido a ciegas, que es justo lo que no
	# queremos. Sigue anunciándose antes de que juegues (pilar 4): lo que cambia
	# es que ahora el anuncio está hecho MIRÁNDOTE las cartas.
	if brain != null:
		for e in enemies:
			if e.is_alive() and e.template.intent_mode == "brain":
				e.current_intent = brain.choose(self, e)
	phase = Phase.PLAYER_MAIN
	# LA ORDALÍA pendiente se cobra AHORA, con la mano ya repartida: la prueba se
	# hace mirando el turno que estás a punto de perder. La resuelve la UI
	# (`resolve_ordeal`); en headless simplemente queda pendiente y no bloquea a
	# nadie — el motor no depende de que exista una pantalla.
	if player.power_stacks("ordalia") > 0:
		pending_ordeal = {
			"hits": 2 if player.power_stacks("ordalia") < 3 else 3,
			# La ventana se cierra según avanza el combate: al turno 10 hay que
			# tener el pulso fino.
			"window": maxf(1.25 - 0.05 * float(turn), 0.6),
		}
		bus.emit_event("ordeal_started", pending_ordeal.duplicate())


func _effects_need_enemy_target(effs: Array) -> bool:
	for eff in effs:
		if eff.get("target", "") == "enemy":
			return true
	return false


## Efectos extra de los bloques symbiosis cuya condición se cumple AHORA (§4.2).
func _symbiosis_effects(ci: CardInstance) -> Array:
	var out: Array = []
	for block in ci.effective_symbiosis(db):
		if _symbiosis_met(ci, block):
			out.append_array((block.get("effects", []) as Array).duplicate(true))
	return out


func _symbiosis_met(ci: CardInstance, block: Dictionary) -> bool:
	var host: String = block.get("host", "")
	match block.get("zone", ""):
		"played_this_combat":
			for tid in played_template_ids:
				if _matches_host(tid, host):
					return true
			return false
		"in_hand":
			for other in cards.hand:
				if other == ci:
					continue
				for tid in other.counts_as_ids():
					if _matches_host(tid, host):
						return true
			return false
	assert(false, "zona symbiosis desconocida: " + str(block.get("zone", "")))
	return false


func _matches_host(template_id: String, host: String) -> bool:
	if host.begins_with("family:"):
		return db.card(template_id).family == host.substr(7)
	return template_id == host


func _register_played(ci: CardInstance) -> void:
	for tid in ci.counts_as_ids():
		if not played_template_ids.has(tid):
			played_template_ids.append(tid)


## El ÚNICO sitio donde se leen los importes de una carta. Lo que dice la carta es
## lo que hace la carta: no hay multiplicador de por medio. La MONEDA tampoco lo
## rompe: la tirada elige brazo, y el brazo se encola tal cual está escrito.
func _enqueue_effect(eff: Dictionary, card_type: String, target, ci: CardInstance = null) -> void:
	var op: String = eff.get("op", "")
	match op:
		"flip":
			# La tirada sale del stream "combat": misma semilla, misma moneda.
			var won := rng.randi_range("combat", 0, 1) == 1
			var doble_max := 0
			if ci != null and not ci.is_hybrid():
				doble_max = db.card(ci.template_id).doble_max
			bus.emit_event("flip_resolved", {"won": won, "card": ci})
			if won and doble_max > 0 and _any_enemy_alive():
				# DOBLE O NADA: el bote se difiere a la decisión del jugador. Si
				# había otro bote esperando (Sello del Enjambre repite la carta),
				# el primero se cobra solo antes de abrir el segundo.
				if not pending_double.is_empty():
					double_collect()
					# `double_collect` resuelve la cola entera y puede cerrar el
					# combate: sin revalidar, se abría un bote nuevo sobre un
					# combate ya terminado y la UI sacaba el tenedor encima.
					if not _any_enemy_alive() or phase != Phase.PLAYER_MAIN:
						return
				pending_double = {
					"effects": (eff.get("win", []) as Array).duplicate(true),
					"lose": (eff.get("lose", []) as Array).duplicate(true),
					"mult": 1, "relances": 0, "max": doble_max,
					"target": target, "ctype": card_type, "card": ci,
					# EL ×2 DE LA MONEDA VIAJA CON EL BOTE. El bote se cobra más
					# tarde, cuando `_mult_carta` ya se ha restaurado a 1: sin
					# guardarlo aquí, el burgués pagaba el castigo de la cruz pero
					# nunca cobraba el premio de la cara en sus cartas de tirada.
					"moneda": _mult_carta,
				}
				bus.emit_event("double_offered", {"card": ci, "mult": 1, "relances": 0})
				return
			for sub in (eff.get("win", []) if won else eff.get("lose", [])) as Array:
				_enqueue_effect(sub, card_type, target, ci)
		"pay_debt":
			# También se paga a moneda: cara y pagas la mitad.
			var deuda_a_pagar: int = int(eff["amount"])
			if character == "burgues" and _tirar_moneda("pago") > 1.0:
				deuda_a_pagar = maxi(1, deuda_a_pagar / 2)
			queue.enqueue(Actions.pay_debt(player, deuda_a_pagar, bool(eff.get("force", false))))
		"pagar_vida_max":
			# LA CARNE COMO MONEDA. Lo que cuesta esta carta no es energía: es
			# TECHO. Y como no es daño recibido, NO rompe la racha de no-hit — el
			# leproso puede cerrar un combate sin un rasguño y aun así irse
			# consumiendo. Ese es todo su tema.
			queue.enqueue(Actions.pagar_vida_max(player, int(eff["amount"])))
		"traspasar_deuda":
			# LA HIPOTECA: tu deuda deja de ser tuya. Cada stack que llevas encima
			# se le pone al bicho, y a partir de ahí le come a él. Cuanta más
			# lleves, más grande es el traspaso: el riesgo se vuelve munición.
			# En UNA acción: o se le cuelga a él y se te quita a ti, o no pasa nada.
			# El aviso lo da la acción al resolverse, no el encolado — anunciarlo
			# antes hacía que sonara la hipoteca de un traspaso que luego fizzlaba.
			for tgt in _resolve_targets(eff.get("target", "enemy"), target):
				queue.enqueue(Actions.traspasar_deuda(player, tgt))
		"damage":
			var base: int = int(eff["amount"]) + player.power_stacks("strength")
			var amount: int = int(round(float(base) * _mult_carta))
			var elem := String(eff.get("element", ""))
			for tgt in _resolve_targets(eff.get("target", "enemy"), target):
				# EL ELEMENTO ATRAVIESA. Si el golpe lleva el elemento que ese bicho
				# teme, el bloqueo no cuenta: no se resta, no se descuenta, pasa.
				var pierce: bool = elem != "" and tgt is EnemyUnit 					and (tgt as EnemyUnit).elemento == elem
				if pierce:
					bus.emit_event("grieta_abierta", {"target": tgt, "element": elem})
				queue.enqueue(Actions.damage(player, tgt, amount,
					card_type == "attack", pierce))
		"block":
			queue.enqueue(Actions.block(player,
				int(eff["amount"])))
		"draw":
			queue.enqueue(Actions.draw(int(eff["amount"])))
		"energy":
			queue.enqueue(Actions.gain_energy(int(eff["amount"])))
		"heal":
			queue.enqueue(Actions.heal(player, int(eff["amount"])))
		"apply_power":
			var stacks: int = int(eff["stacks"])
			for tgt in _resolve_targets(eff.get("target", "self"), target):
				queue.enqueue(Actions.apply_power(player, tgt, eff["power"], stacks))
		"pustula":
			# LA TIRADA DE LA PÚSTULA. Cara: pincha. Cruz: se pudre y se va del
			# mazo para siempre. Va por el stream "combat" como todo lo que
			# decide una jugada, así que una misma semilla la repite igual.
			if rng.randf01("combat") < 0.5:
				for tgt in _resolve_targets("enemy", target):
					queue.enqueue(Actions.damage(player, tgt, int(eff["amount"]), true))
				bus.emit_event("pustula_pincha", {"card": ci})
			else:
				bus.emit_event("pustula_se_pudre", {"card": ci})
		_:
			assert(false, "op desconocida: " + op)


## Tira la moneda del burgués. Devuelve el multiplicador de daño (2.0 si gana) y,
## si pierde, le apunta un punto de DEUDA. Sale del stream "combat" como todo lo
## que decide una jugada.
func _tirar_moneda(motivo: String) -> float:
	var cara := rng.randi_range("combat", 0, 1) == 1
	bus.emit_event("flip_resolved", {"won": cara, "card": null, "motivo": motivo})
	if cara:
		return MONEDA_MULT
	queue.enqueue(Actions.apply_power(player, player, "deuda", MONEDA_CASTIGO))
	return 1.0


func _resolve_targets(target_kind: String, chosen) -> Array:
	match target_kind:
		"self":
			return [player]
		"enemy":
			# Un efecto autorado al que se le olvide el `target` llegaría aquí con
			# `chosen` a null y reventaría en `target.take_damage`. Se cae al
			# primer bicho vivo: peor puntería, pero el combate no se rompe.
			if chosen == null or not chosen.is_alive():
				for e in enemies:
					if e.is_alive():
						return [e]
				return []
			return [chosen]
		"all_enemies":
			var alive: Array = []
			for e in enemies:
				if e.is_alive():
					alive.append(e)
			return alive
	assert(false, "target desconocido: " + target_kind)
	return []



func _execute_intent(e: EnemyUnit) -> void:
	var intent := e.current_intent
	# Los multigolpes encolan N acciones separadas, no una suma: cada impacto
	# tiene que verse, sonar y sacudir por su cuenta (y las Espinas responden a
	# cada uno). Vale para `attack` y para `ritual`.
	var times: int = maxi(int(intent.get("times", 1)), 1)
	match intent.get("move", ""):
		"attack":
			var amount: int = int(intent["amount"]) + e.power_stacks("strength")
			for _i in times:
				queue.enqueue(Actions.damage(e, player, amount, true))
		"block":
			queue.enqueue(Actions.block(e, int(intent["amount"])))
		"heal":
			queue.enqueue(Actions.heal(e, int(intent["amount"])))
		"apply_power":
			var tgt = player if intent.get("target", "player") == "player" else e
			queue.enqueue(Actions.apply_power(e, tgt, intent["power"], int(intent["stacks"])))
		"steal_cards":
			queue.enqueue(Actions.steal_cards(e, int(intent.get("amount", 1))))
		"ordeal":
			# LA ORDALÍA se anuncia un turno antes: te clava las pruebas y las
			# pasas (o no) al empezar TU turno. Avisada, como todo en este juego.
			queue.enqueue(Actions.apply_power(e, player, "ordalia",
				int(intent.get("stacks", 1))))
		"seal_cards":
			# Un sello es un power con caducidad: el tipo de carta decide cuál.
			var sello := "sello_ataque" if String(intent.get("card_type", "attack")) == "attack" \
				else "sello_guardia"
			queue.enqueue(Actions.apply_power(e, player, sello, int(intent.get("stacks", 1))))
		"ritual":
			# EL ESPECIAL. Pega fuerte y encima te clava el estado que castiga a TU
			# baraja: no es "más daño", es daño en tu punto débil.
			var amount: int = int(intent.get("amount", 0))
			for _i in times:
				queue.enqueue(Actions.damage(e, player, amount, true))
			var by_deck: Dictionary = intent.get("power_by_deck", {})
			var power_id := String(by_deck.get(character, by_deck.get("leproso", "")))
			var stacks: int = int(intent.get("stacks", 0))
			if power_id != "" and stacks > 0:
				queue.enqueue(Actions.apply_power(e, player, power_id, stacks))
		_:
			assert(false, "move de intent desconocido: " + str(intent))


func _roll_intent(e: EnemyUnit) -> void:
	if e.template.intent_mode == "brain" and brain != null:
		e.current_intent = brain.choose(self, e)
	elif e.template.intent_mode == "random":
		e.current_intent = rng.pick("combat", e.template.intents)
	else:
		e.current_intent = e.template.intents[e.intent_index % e.template.intents.size()]


func _roll_next_intent(e: EnemyUnit) -> void:
	e.intent_index += 1
	_roll_intent(e)


func _check_combat_end() -> bool:
	if phase == Phase.VICTORY or phase == Phase.DEFEAT:
		return true
	# LA SALA DE AYUDA no se gana: nace sin bichos y sin ellos "todos muertos" es
	# cierto desde el primer robo, así que sin este pestillo el motor la daba por
	# ganada y se desmontaba sola —sin mano, sin vida, sin nada que enseñar.
	if sala_ayuda:
		return false
	# Matar al ladrón te devuelve lo tuyo, y ese es medio incentivo para ir a por
	# él: las cartas robadas caen a tu descarte en cuanto cae él.
	_return_stolen(false)
	if not player.is_alive():
		phase = Phase.DEFEAT
		_teardown()
		bus.emit_event("combat_ended", {"victory": false})
		return true
	for e in enemies:
		if e.is_alive():
			return false
	phase = Phase.VICTORY
	# El EMBARGO se cobra fuera del combate: snapshot ANTES de que _teardown
	# limpie los powers, o la cuenta se pierde con ellos.
	embargo_final = player.power_stacks("embargo")
	plasma_dropped = 0
	for e in enemies:
		if e.template.drops_plasma:
			plasma_dropped += 1
	_teardown()
	bus.emit_event("combat_ended", {"victory": true})
	return true


## Devuelve al descarte lo que hayan robado los bichos MUERTOS (o todos, si el
## combate se acaba). El mazo tiene que quedar entero pase lo que pase: robar
## sólo te lo desordena durante la pelea.
func _return_stolen(force_all: bool) -> void:
	for e in enemies:
		if e.stolen_cards.is_empty():
			continue
		if not force_all and e.is_alive():
			continue
		cards.return_cards(e.stolen_cards)
		bus.emit_event("cards_returned", {"source": e, "target": player,
			"cards": e.stolen_cards.duplicate(), "amount": e.stolen_cards.size()})
		e.stolen_cards.clear()


## Rompe los ciclos power↔combatant↔engine al acabar (RefCounted no recoge ciclos).
func _teardown() -> void:
	_return_stolen(true)
	player.clear_powers()
	for e in enemies:
		e.clear_powers()
