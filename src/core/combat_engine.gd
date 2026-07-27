class_name CombatEngine
extends RefCounted
## Orquestador del combate: FSM de fases, energía, intents SIEMPRE visibles (GDD
## pilar 4), traducción de effects de carta a acciones, y cola central (R1-R6).
## R5: la cola se drena por completo antes de cada cambio de fase.

enum Phase { SETUP, PLAYER_TURN_START, PLAYER_MAIN, PLAYER_TURN_END, ENEMY_TURN, VICTORY, DEFEAT }

const BASE_ENERGY: int = 3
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
var harvest_part_ids: Array = []
var plasma_dropped: int = 0
var played_template_ids: Array = []   # historial para symbiosis "played_this_combat" (§4.2)


class EnemyUnit:
	extends Combatant
	var template: EnemyTemplate
	var intent_index: int = 0
	var current_intent: Dictionary = {}

	static func from_template(t: EnemyTemplate) -> EnemyUnit:
		var e := EnemyUnit.new()
		e.template = t
		e.display_name = t.name
		e.max_hp = t.max_hp
		e.hp = t.max_hp
		return e


func start(p_db: Db, p_rng: RngService, p_player: Combatant, deck: Array, enemy_ids: Array) -> void:
	db = p_db
	rng = p_rng
	player = p_player
	for eid in enemy_ids:
		var unit := EnemyUnit.from_template(db.enemy(eid))
		enemies.append(unit)
		_roll_intent(unit)
	cards.setup(deck, rng)
	for ci in deck:
		for c in ci.curses:
			active_curses[c] = true
	# Keywords de SETUP de las partes (espinas de caparazón) — duck-typing: un
	# Combatant pelado no las tiene.
	if player.has_method("combat_start_powers"):
		for entry in player.combat_start_powers():
			player.add_power(self, entry["power"], entry["stacks"])
	bus.emit_event("combat_started", {"enemies": enemies})
	_begin_player_turn()


## Intents visibles: SIEMPRE consultable, no negociable (GDD §5).
func current_intents() -> Array:
	var out: Array = []
	for e in enemies:
		if e.is_alive():
			out.append({"enemy": e, "intent": e.current_intent.duplicate(true)})
	return out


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
	free_next_card = false
	ci.times_played += 1
	var ctype := ci.effective_type(db)
	# Una carta nacida de un sacrificio se consume siempre, diga lo que diga la
	# plantilla: ese es el precio de haberla creado a mitad de turno.
	var exhausts := ci.ephemeral or Seals.forces_exhaust(ci)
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
	if Seals.has(ci, "coro"):
		free_next_card = true
	_register_played(ci)
	if not extra.is_empty():
		bus.emit_event("symbiosis_triggered", {"card": ci})
	if exhausts:
		cards.exhaust_card(ci)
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
		_execute_intent(e)
		queue.resolve_all(self)
		bus.emit_event("turn_ended", {"who": e})
		queue.resolve_all(self)
		_roll_next_intent(e)
		if _check_combat_end():
			return
	_begin_player_turn()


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
		"harvest_part_ids": harvest_part_ids.duplicate(),
		"plasma_dropped": plasma_dropped,
		"embargo_stacks": embargo_final,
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
	for i in int(pd["mult"]):
		for eff in pd["effects"]:
			_enqueue_effect(eff, pd["ctype"], pd["target"], pd["card"])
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
	# Las maldiciones muerden aqui: antes de que puedas hacer nada.
	if active_curses.has("fragil"):
		player.energy = maxi(0, player.energy - 1)
	if active_curses.has("sangria"):
		queue.enqueue(Actions.lose_hp(null, player, 2))
	var auto_block := _player_stat("block_on_turn_start")
	if auto_block > 0:
		queue.enqueue(Actions.block(player, auto_block))
	var auto_heal := _player_stat("heal_on_turn_start")
	if auto_heal > 0:
		queue.enqueue(Actions.heal(player, auto_heal))
	bus.emit_event("turn_started", {"who": player})
	queue.resolve_all(self)
	var draw_n := BASE_DRAW + _player_draw_bonus()
	if active_curses.has("ciego"):
		draw_n = maxi(1, draw_n - 1)
	cards.draw(draw_n)
	if _check_combat_end():
		return
	phase = Phase.PLAYER_MAIN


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
				pending_double = {
					"effects": (eff.get("win", []) as Array).duplicate(true),
					"lose": (eff.get("lose", []) as Array).duplicate(true),
					"mult": 1, "relances": 0, "max": doble_max,
					"target": target, "ctype": card_type, "card": ci,
				}
				bus.emit_event("double_offered", {"card": ci, "mult": 1, "relances": 0})
				return
			for sub in (eff.get("win", []) if won else eff.get("lose", [])) as Array:
				_enqueue_effect(sub, card_type, target, ci)
		"pay_debt":
			queue.enqueue(Actions.pay_debt(player, int(eff["amount"]), bool(eff.get("force", false))))
		"damage":
			var amount: int = int(eff["amount"]) 				+ player.power_stacks("strength") + _player_stat("damage_bonus")
			for tgt in _resolve_targets(eff.get("target", "enemy"), target):
				queue.enqueue(Actions.damage(player, tgt, amount, card_type == "attack"))
		"block":
			queue.enqueue(Actions.block(player,
				int(eff["amount"]) + _player_stat("block_bonus")))
		"draw":
			queue.enqueue(Actions.draw(int(eff["amount"])))
		"energy":
			queue.enqueue(Actions.gain_energy(int(eff["amount"])))
		"heal":
			queue.enqueue(Actions.heal(player, int(eff["amount"])))
		"apply_power":
			var stacks: int = int(eff["stacks"])
			if eff.get("power", "") == "pudredumbre":
				stacks += _player_stat("pudredumbre_bonus")
			for tgt in _resolve_targets(eff.get("target", "self"), target):
				queue.enqueue(Actions.apply_power(player, tgt, eff["power"], stacks))
		_:
			assert(false, "op desconocida: " + op)


func _resolve_targets(target_kind: String, chosen) -> Array:
	match target_kind:
		"self":
			return [player]
		"enemy":
			return [chosen]
		"all_enemies":
			var alive: Array = []
			for e in enemies:
				if e.is_alive():
					alive.append(e)
			return alive
	assert(false, "target desconocido: " + target_kind)
	return []


## Duck-typing: Creature (commit de evolución) aporta stat_bonus(); un Combatant pelado, no.
func _player_stat(stat: String) -> int:
	if player.has_method("stat_bonus"):
		return player.stat_bonus(stat)
	return 0


func _player_draw_bonus() -> int:
	if player.has_method("draw_bonus"):
		return player.draw_bonus(turn == 1)
	return 0


func _execute_intent(e: EnemyUnit) -> void:
	var intent := e.current_intent
	match intent.get("move", ""):
		"attack":
			var amount: int = int(intent["amount"]) + e.power_stacks("strength")
			queue.enqueue(Actions.damage(e, player, amount, true))
		"block":
			queue.enqueue(Actions.block(e, int(intent["amount"])))
		"heal":
			queue.enqueue(Actions.heal(e, int(intent["amount"])))
		"apply_power":
			var tgt = player if intent.get("target", "player") == "player" else e
			queue.enqueue(Actions.apply_power(e, tgt, intent["power"], int(intent["stacks"])))
		_:
			assert(false, "move de intent desconocido: " + str(intent))


func _roll_intent(e: EnemyUnit) -> void:
	if e.template.intent_mode == "random":
		e.current_intent = rng.pick("combat", e.template.intents)
	else:
		e.current_intent = e.template.intents[e.intent_index % e.template.intents.size()]


func _roll_next_intent(e: EnemyUnit) -> void:
	e.intent_index += 1
	_roll_intent(e)


func _check_combat_end() -> bool:
	if phase == Phase.VICTORY or phase == Phase.DEFEAT:
		return true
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
	# Harvest (GDD §3): cada enemigo derrotado deja SU parte. El bestiario es la tienda.
	harvest_part_ids = []
	plasma_dropped = 0
	for e in enemies:
		if e.template.part_drop != "":
			harvest_part_ids.append(e.template.part_drop)
		if e.template.drops_plasma:
			plasma_dropped += 1
	_teardown()
	bus.emit_event("combat_ended", {"victory": true})
	return true


## Rompe los ciclos power↔combatant↔engine al acabar (RefCounted no recoge ciclos).
func _teardown() -> void:
	player.clear_powers()
	for e in enemies:
		e.clear_powers()
